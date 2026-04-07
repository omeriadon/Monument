//
//  SceneManager.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import ARKit
import Observation
import RealityKit
import SwiftUI
import UIKit

enum BlockToolMode: String, CaseIterable, Identifiable {
	case add = "Add"
	case delete = "Delete"
	var id: Self { self }
}

@Observable
final class SceneManager {
	private weak var arView: ARView?
	private let placementResolver = PlacementResolver()
	private let baseBlockColor = UIColor(white: 0.975, alpha: 1.0)
	private let selectedBlockColor = UIColor(red: 0.88, green: 0.58, blue: 0.58, alpha: 1.0)
	private let placementPreviewColor = UIColor(white: 0.985, alpha: 0.6)

	private var gridOrigin: SIMD3<Float>?
	private var trackedPlaneIdentifier: UUID?
	private var sceneAnchor: AnchorEntity?
	private var blocksRoot = Entity()
	private var blockEntitiesByIndex: [GridIndex: ModelEntity] = [:]
	private var selectedBlockIndex: GridIndex?
	private var placementPreviewEntity: ModelEntity?

	private var occupiedBlocks: Set<GridIndex> = []
	private var currentTarget: PlacementTarget?
	var toolMode: BlockToolMode = .add
	var isSessionReady = false
	var loadingMessage = "Preparing AR..."
	var canPerformPrimaryAction: Bool {
		guard isSessionReady else { return false }
		switch toolMode {
		case .add:
			return currentTarget != nil
		case .delete:
			return selectedBlockIndex != nil
		}
	}

	func setARView(_ view: ARView) {
		arView = view
		placementResolver.arView = view
	}

	func markSessionStarting() {
		isSessionReady = false
		loadingMessage = "Starting camera..."
	}

	func updatePlane(_ planeAnchor: ARPlaneAnchor) {
		if trackedPlaneIdentifier == nil {
			trackedPlaneIdentifier = planeAnchor.identifier
		}
		guard trackedPlaneIdentifier == planeAnchor.identifier else { return }

		if gridOrigin == nil {
			let origin = SIMD3<Float>(
				planeAnchor.transform.columns.3.x,
				planeAnchor.transform.columns.3.y,
				planeAnchor.transform.columns.3.z
			)
			gridOrigin = origin
			placementResolver.gridOrigin = origin
			createRootAnchorIfNeeded(origin: origin)
			isSessionReady = true
			loadingMessage = "Ready"
		}
	}

	func updateTrackingState(_ trackingState: ARCamera.TrackingState) {
		guard !isSessionReady else { return }
		switch trackingState {
		case .normal:
			loadingMessage = "Move device to detect a floor..."
		case .notAvailable:
			loadingMessage = "AR tracking unavailable."
		case .limited(let reason):
			switch reason {
			case .initializing:
				loadingMessage = "Initializing tracking..."
			case .excessiveMotion:
				loadingMessage = "Move device more slowly..."
			case .insufficientFeatures:
				loadingMessage = "Point at a textured surface..."
			case .relocalizing:
				loadingMessage = "Relocalizing..."
			@unknown default:
				loadingMessage = "Tracking limited..."
			}
		}
	}

	func updateAimState() {
		guard sceneAnchor != nil else { return }
		currentTarget = placementResolver.resolveTarget(occupied: occupiedBlocks)
		let hoveredBlock = placementResolver.resolveHoveredBlock(occupied: occupiedBlocks)
		switch toolMode {
		case .add:
			updateSelectedBlock(nil)
			updatePlacementPreview(for: currentTarget)
		case .delete:
			hidePlacementPreview()
			updateSelectedBlock(hoveredBlock)
		}
	}

	func performPrimaryAction() {
		switch toolMode {
		case .add:
			placeBlockAtCrosshair()
		case .delete:
			deleteSelectedBlock()
		}
	}

	func placeBlockAtCrosshair() {
		guard sceneAnchor != nil else { return }
		guard toolMode == .add else { return }
		let target = currentTarget ?? placementResolver.resolveTarget(occupied: occupiedBlocks)
		guard let target else { return }
		guard !occupiedBlocks.contains(target.index) else { return }

		occupiedBlocks.insert(target.index)
		let cube = CubeFactory.makeCube(color: baseBlockColor)
		cube.position = GridAnchor.centerLocal(for: target.index)
		blocksRoot.addChild(cube)
		blockEntitiesByIndex[target.index] = cube
		updateAimState()
	}

	func deleteSelectedBlock() {
		guard toolMode == .delete else { return }
		guard let selectedBlockIndex else { return }
		guard let cube = blockEntitiesByIndex[selectedBlockIndex] else { return }
		cube.removeFromParent()
		blockEntitiesByIndex.removeValue(forKey: selectedBlockIndex)
		occupiedBlocks.remove(selectedBlockIndex)
		self.selectedBlockIndex = nil
		updateAimState()
	}

	func teardown() {
		selectedBlockIndex = nil
		currentTarget = nil
		trackedPlaneIdentifier = nil
		gridOrigin = nil
		occupiedBlocks.removeAll()
		blockEntitiesByIndex.removeAll()
		blocksRoot = Entity()
		placementPreviewEntity = nil
		isSessionReady = false
		loadingMessage = "Preparing AR..."

		if let sceneAnchor {
			sceneAnchor.removeFromParent()
		}
		sceneAnchor = nil
	}

	private func createRootAnchorIfNeeded(origin: SIMD3<Float>) {
		guard sceneAnchor == nil, let arView else { return }
		let anchor = AnchorEntity(world: origin)
		anchor.orientation = GridAnchor.orientation
		anchor.addChild(blocksRoot)
		arView.scene.addAnchor(anchor)
		sceneAnchor = anchor
	}

	private func updateSelectedBlock(_ newSelected: GridIndex?) {
		if selectedBlockIndex == newSelected { return }
		if let old = selectedBlockIndex, let cube = blockEntitiesByIndex[old] {
			CubeFactory.applyCubeColor(cube, color: baseBlockColor)
		}
		selectedBlockIndex = newSelected
		if let selected = selectedBlockIndex, let cube = blockEntitiesByIndex[selected] {
			CubeFactory.applyCubeColor(cube, color: selectedBlockColor)
		}
	}

	private func updatePlacementPreview(for target: PlacementTarget?) {
		guard let target else {
			hidePlacementPreview()
			return
		}
		let preview = ensurePlacementPreview()
		preview.isEnabled = true
		preview.position = GridAnchor.centerLocal(for: target.index)
	}

	private func hidePlacementPreview() {
		placementPreviewEntity?.isEnabled = false
	}

	private func ensurePlacementPreview() -> ModelEntity {
		if let placementPreviewEntity { return placementPreviewEntity }
		let preview = CubeFactory.makePlacementPreviewCube(color: placementPreviewColor)
		preview.isEnabled = false
		sceneAnchor?.addChild(preview)
		placementPreviewEntity = preview
		return preview
	}
}
