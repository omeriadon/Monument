//
//  ARSessionController.swift
//  Monument
//
//  Created by Codex on 8/4/2026.
//

import ARKit
import AVFoundation
import Foundation
import Observation
import OSLog
import RealityKit
import SwiftUI
import UIKit

enum ARSessionPhase: Equatable {
	case idle
	case requestingCamera
	case startingSession
	case trackingInitializing
	case scanningSurface
	case ready
	case interrupted
	case relocalizing
	case unsupported
	case failed

	var title: String {
		switch self {
		case .idle:
			"Standby"
		case .requestingCamera:
			"Camera"
		case .startingSession:
			"Starting"
		case .trackingInitializing:
			"Tracking"
		case .scanningSurface:
			"Scanning"
		case .ready:
			"Ready"
		case .interrupted:
			"Paused"
		case .relocalizing:
			"Relocalizing"
		case .unsupported:
			"Unsupported"
		case .failed:
			"Unavailable"
		}
	}

	var defaultMessage: String {
		switch self {
		case .idle:
			"Preparing AR shell..."
		case .requestingCamera:
			"Requesting camera access..."
		case .startingSession:
			"Starting the AR session..."
		case .trackingInitializing:
			"Initializing tracking..."
		case .scanningSurface:
			"Look at the floor to place the grid."
		case .ready:
			"AR interaction is live."
		case .interrupted:
			"Return to the app to continue."
		case .relocalizing:
			"Re-aligning the world..."
		case .unsupported:
			"This device does not support world tracking."
		case .failed:
			"AR could not start."
		}
	}

	var progressValue: Double? {
		switch self {
		case .idle:
			0.05
		case .requestingCamera:
			0.16
		case .startingSession:
			0.32
		case .trackingInitializing:
			0.56
		case .scanningSurface:
			0.78
		case .ready:
			1.0
		case .interrupted:
			nil
		case .relocalizing:
			nil
		case .unsupported:
			nil
		case .failed:
			nil
		}
	}
}

@Observable
@MainActor
final class ARSessionController: NSObject, ARSessionDelegate {
	let worldState: WorldState

	var phase: ARSessionPhase = .idle
	var statusMessage = ARSessionPhase.idle.defaultMessage
	var failureMessage: String?
	var isLiDARSupported = false
	var isLiDARActive = false

	var allowsInteraction: Bool {
		phase == .ready
	}

	@ObservationIgnored private let signposter = OSSignposter(
		subsystem: "com.omeriadon.Monument",
		category: "ARStartup"
	)
	@ObservationIgnored private var startupInterval: OSSignpostIntervalState?
	@ObservationIgnored private var arView: ARView?
	@ObservationIgnored private weak var hostView: UIView?
	@ObservationIgnored private var displayLink: CADisplayLink?
	@ObservationIgnored private var hasActivated = false
	@ObservationIgnored private var isTrackingNormal = false
	@ObservationIgnored private var lastAimTick: CFTimeInterval = 0
	@ObservationIgnored private let aimInterval: CFTimeInterval = 1.0 / 20.0

	init(worldState: WorldState) {
		self.worldState = worldState
		super.init()
	}

	func activate() async {
		guard !hasActivated else { return }
		guard ARWorldTrackingConfiguration.isSupported else {
			phase = .unsupported
			statusMessage = ARSessionPhase.unsupported.defaultMessage
			return
		}

		hasActivated = true
		setPhase(.requestingCamera)

		let authorized = await requestCameraAccess()
		guard authorized else {
			failureMessage = "Camera access is required to play Monument."
			setPhase(.failed, message: failureMessage)
			return
		}

		setPhase(.startingSession)
		startupInterval = signposter.beginInterval("PlayGameStartup")

		let arView = ARView(frame: .zero)
		arView.automaticallyConfigureSession = false
		arView.renderOptions = [.disableMotionBlur, .disableDepthOfField]
		arView.environment.background = .cameraFeed()
		arView.session.delegate = self

			self.arView = arView
			worldState.attachARView(arView)
			attachARViewIfPossible()
			attachDisplayLink()

		let config = makeConfiguration()
		arView.session.run(config)

		setPhase(.trackingInitializing)
	}

	func attach(to container: UIView) {
		hostView = container
		attachARViewIfPossible()
	}

	func handleScenePhase(_ scenePhase: ScenePhase) {
		switch scenePhase {
		case .active:
			if phase == .ready {
				worldState.resumeAim()
			}
		case .inactive, .background:
			worldState.suspendAim()
		@unknown default:
			break
		}
	}

	func shutdown() {
		displayLink?.invalidate()
		displayLink = nil

		if let arView {
			arView.session.pause()
			arView.session.delegate = nil
			arView.removeFromSuperview()
		}

		arView = nil
		hostView = nil
		startupInterval = nil
		isTrackingNormal = false
		isLiDARActive = false
		isLiDARSupported = false
		failureMessage = nil
		hasActivated = false
		lastAimTick = 0
		worldState.teardown()
		setPhase(.idle)
	}

	@objc private func tick(_ sender: CADisplayLink) {
		guard (sender.timestamp - lastAimTick) >= aimInterval else { return }
		lastAimTick = sender.timestamp

		guard phase != .failed, phase != .unsupported, phase != .interrupted else { return }

		if isTrackingNormal, !worldState.isSceneReady {
			worldState.attemptGridOriginAcquisition()
		}

		if isTrackingNormal, worldState.isSceneReady {
			transitionToReady()
		}

		if phase == .ready {
			worldState.refreshAimState()
		}
	}

	func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
		let planes = anchors.compactMap { $0 as? ARPlaneAnchor }
		for plane in planes {
			worldState.updatePlane(plane)
		}
		if isTrackingNormal, worldState.isSceneReady {
			transitionToReady()
		}
	}

	func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
		let planes = anchors.compactMap { $0 as? ARPlaneAnchor }
		for plane in planes {
			worldState.updatePlane(plane)
		}
		if isTrackingNormal, worldState.isSceneReady {
			transitionToReady()
		}
	}

	func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
		switch camera.trackingState {
		case .normal:
			isTrackingNormal = true
			worldState.attemptGridOriginAcquisition()
			if worldState.isSceneReady {
				transitionToReady()
			} else {
				setPhase(.scanningSurface)
			}
		case .notAvailable:
			isTrackingNormal = false
			failureMessage = "AR tracking is unavailable on this device right now."
			setPhase(.failed, message: failureMessage)
			worldState.suspendAim()
		case .limited(let reason):
			isTrackingNormal = false
			worldState.suspendAim()
			switch reason {
			case .initializing:
				setPhase(.trackingInitializing)
			case .excessiveMotion:
				setPhase(.trackingInitializing, message: "Move the device more slowly.")
			case .insufficientFeatures:
				setPhase(.scanningSurface, message: "Point at a textured floor or surface.")
			case .relocalizing:
				setPhase(.relocalizing)
			@unknown default:
				setPhase(.trackingInitializing, message: "Tracking is limited.")
			}
		}
	}

	func sessionWasInterrupted(_ session: ARSession) {
		worldState.suspendAim()
		setPhase(.interrupted)
	}

	func sessionInterruptionEnded(_ session: ARSession) {
		worldState.suspendAim()
		setPhase(.relocalizing)
	}

	func session(_ session: ARSession, didFailWithError error: any Error) {
		failureMessage = error.localizedDescription
		worldState.suspendAim()
		setPhase(.failed, message: "AR failed: \(error.localizedDescription)")
	}

	private func transitionToReady() {
		guard phase != .ready else { return }
		worldState.resumeAim()
		setPhase(.ready)
		if let startupInterval {
			signposter.endInterval("PlayGameStartup", startupInterval)
			self.startupInterval = nil
		}
	}

	private func setPhase(_ newPhase: ARSessionPhase, message: String? = nil) {
		phase = newPhase
		statusMessage = message ?? newPhase.defaultMessage
	}

	private func attachARViewIfPossible() {
		guard let hostView, let arView else { return }
		guard arView.superview !== hostView else { return }

		arView.removeFromSuperview()
		arView.frame = hostView.bounds
		arView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
		hostView.addSubview(arView)
		hostView.sendSubviewToBack(arView)
		worldState.refreshAimState()
	}

	private func requestCameraAccess() async -> Bool {
		switch AVCaptureDevice.authorizationStatus(for: .video) {
		case .authorized:
			true
		case .notDetermined:
			await AVCaptureDevice.requestAccess(for: .video)
		case .denied, .restricted:
			false
		@unknown default:
			false
		}
	}

	private func makeConfiguration() -> ARWorldTrackingConfiguration {
		let config = ARWorldTrackingConfiguration()
		config.planeDetection = [.horizontal]
		isLiDARSupported = supportsSceneDepth
		isLiDARActive = false

		return config
	}

	private var supportsSceneDepth: Bool {
		guard #available(iOS 14.0, *) else { return false }
		return ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth)
			|| ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
	}

	private func attachDisplayLink() {
		let displayLink = CADisplayLink(target: self, selector: #selector(tick(_:)))
		displayLink.preferredFramesPerSecond = 30
		displayLink.add(to: .main, forMode: .common)
		self.displayLink = displayLink
	}
}
