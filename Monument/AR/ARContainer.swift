//
//  ARContainer.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import ARKit
import Foundation
import RealityKit
import SwiftUI

struct ARContainer: UIViewRepresentable {
	var sceneManager: SceneManager

	func makeUIView(context: Context) -> ARView {
		let arView = ARView(frame: .zero)
		let config = ARWorldTrackingConfiguration()
		config.planeDetection = .horizontal

		// Enable LiDAR-powered reconstruction/depth when the device supports it.
		if #available(iOS 13.4, *) {
			if ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) {
				config.sceneReconstruction = .meshWithClassification
			} else if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
				config.sceneReconstruction = .mesh
			}
		}
		if #available(iOS 14.0, *) {
			if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
				config.frameSemantics.insert(.smoothedSceneDepth)
			} else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
				config.frameSemantics.insert(.sceneDepth)
			}
		}

		arView.renderOptions = [.disableMotionBlur, .disableDepthOfField]
		arView.automaticallyConfigureSession = false
		arView.session.delegate = context.coordinator

		sceneManager.setARView(arView)
		sceneManager.markSessionStarting()
		arView.session.run(config)

		let displayLink = CADisplayLink(
			target: context.coordinator,
			selector: #selector(Coordinator.tick)
		)
		displayLink.preferredFramesPerSecond = 30
		displayLink.add(to: RunLoop.main, forMode: .common)
		context.coordinator.displayLink = displayLink
		return arView
	}

	func updateUIView(_ uiView: ARView, context: Context) {}

	static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
		coordinator.displayLink?.invalidate()
		coordinator.displayLink = nil
		uiView.session.pause()
		coordinator.sceneManager.teardown()
	}

	func makeCoordinator() -> Coordinator {
		Coordinator(sceneManager: sceneManager)
	}

	final class Coordinator: NSObject, ARSessionDelegate {
		let sceneManager: SceneManager
		var displayLink: CADisplayLink?
		private var lastGhostUpdateTime: CFTimeInterval = 0
		private let ghostUpdateInterval: CFTimeInterval = 1.0 / 20.0

		init(sceneManager: SceneManager) {
			self.sceneManager = sceneManager
		}

		@objc func tick() {
			guard let displayLink else { return }
			updateGhost(displayLink: displayLink)
		}

		private func updateGhost(displayLink: CADisplayLink) {
			if (displayLink.timestamp - lastGhostUpdateTime) < ghostUpdateInterval { return }
			lastGhostUpdateTime = displayLink.timestamp
			sceneManager.updateAimState()
		}

		func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
			let planes = anchors.compactMap { $0 as? ARPlaneAnchor }
			runOnMain {
				for plane in planes {
					self.sceneManager.updatePlane(plane)
				}
			}
		}

		func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
			let planes = anchors.compactMap { $0 as? ARPlaneAnchor }
			runOnMain {
				for plane in planes {
					self.sceneManager.updatePlane(plane)
				}
			}
		}

		func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
			let trackingState = camera.trackingState
			runOnMain {
				self.sceneManager.updateTrackingState(trackingState)
			}
		}

		private func runOnMain(_ work: @escaping () -> Void) {
			if Thread.isMainThread {
				work()
			} else {
				DispatchQueue.main.async(execute: work)
			}
		}
	}
}
