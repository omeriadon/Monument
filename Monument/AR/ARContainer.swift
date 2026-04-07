//
//  ARContainer.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import ARKit
import RealityKit
import SwiftUI

struct ARContainer: UIViewRepresentable {
	var sceneManager: SceneManager

	func makeUIView(context: Context) -> ARView {
		let arView = ARView(frame: .zero)
		let config = ARWorldTrackingConfiguration()
		config.planeDetection = .horizontal
		if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
			config.sceneReconstruction = .mesh
		}
		arView.renderOptions = [.disableMotionBlur, .disableDepthOfField]
		arView.automaticallyConfigureSession = false
		arView.session.delegate = context.coordinator

		sceneManager.setARView(arView)
		sceneManager.markSessionStarting()
		DispatchQueue.main.async {
			arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
		}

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
			for plane in anchors.compactMap({ $0 as? ARPlaneAnchor }) {
				sceneManager.updatePlane(plane)
			}
		}

		func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
			for plane in anchors.compactMap({ $0 as? ARPlaneAnchor }) {
				sceneManager.updatePlane(plane)
			}
		}

		func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
			sceneManager.updateTrackingState(camera.trackingState)
		}
	}
}
