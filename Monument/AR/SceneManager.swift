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
	case delete = "Delete"
	case add = "Add"

	var id: Self {
		self
	}

	var symbol: String {
		switch self {
		case .delete:
			"minus"
		case .add:
			"plus"
		}
	}
}

/// Represents a selected face for extension operations
struct SelectedFace {
	let blockIndex: GridIndex
	let direction: GridIndex  // Normal direction of the face (e.g., (1,0,0) for +X face)
}

@Observable
final class SceneManager {
	private weak var arView: ARView?
	private let placementResolver = PlacementResolver()
	private let selectedBlockColor = UIColor(red: 0.88, green: 0.58, blue: 0.58, alpha: 1.0)

	private var gridOrigin: SIMD3<Float>?
	private var trackedPlaneIdentifier: UUID?
	private var sceneAnchor: AnchorEntity?
	private var blocksRoot = Entity()
	private var blockEntitiesByIndex: [GridIndex: ModelEntity] = [:]
	private var blockColorsByIndex: [GridIndex: UIColor] = [:]
	private var selectedBlockIndex: GridIndex?
	private var placementPreviewEntity: ModelEntity?
	private var extendPreviewEntities: [ModelEntity] = []

	private var occupiedBlocks: Set<GridIndex> = []
	private var currentTarget: PlacementTarget?
	private var selectedFace: SelectedFace?
	
	var toolMode: BlockToolMode = .add
	private var blockColor: UIColor = UIColor(white: 0.95, alpha: 1.0)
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

	func setPlacementColor(_ color: UIColor) {
		blockColor = color
	}

	func placeBlockAtCrosshair() {
		guard sceneAnchor != nil else { return }
		guard toolMode == .add else { return }
		let target = currentTarget ?? placementResolver.resolveTarget(occupied: occupiedBlocks)
		guard let target else { return }
		guard !occupiedBlocks.contains(target.index) else { return }

		occupiedBlocks.insert(target.index)
		let cube = CubeFactory.makeCube(color: blockColor)
		cube.position = GridAnchor.centerLocal(for: target.index)
		blocksRoot.addChild(cube)
		blockEntitiesByIndex[target.index] = cube
		blockColorsByIndex[target.index] = blockColor
		updateAimState()
	}

	func deleteSelectedBlock() {
		guard toolMode == .delete else { return }
		guard let selectedBlockIndex else { return }
		guard let cube = blockEntitiesByIndex[selectedBlockIndex] else { return }
		cube.removeFromParent()
		blockEntitiesByIndex.removeValue(forKey: selectedBlockIndex)
		blockColorsByIndex.removeValue(forKey: selectedBlockIndex)
		occupiedBlocks.remove(selectedBlockIndex)
		self.selectedBlockIndex = nil
		updateAimState()
	}
	
	// MARK: - Face Extension
	
	/// Selects the face at the crosshair for extension. Returns true if a face was selected.
	@discardableResult
	func selectFaceAtCrosshair() -> Bool {
		guard let hit = placementResolver.resolveBlockHitWithNormal(occupied: occupiedBlocks) else {
			return false
		}
		selectedFace = SelectedFace(blockIndex: hit.index, direction: hit.normal)
		return true
	}

	var canSelectFace: Bool {
		placementResolver.resolveBlockHitWithNormal(occupied: occupiedBlocks) != nil
	}

	/// Erases the block at crosshair immediately (for drag-to-erase)
	func eraseBlockAtCrosshair() {
		guard let hoveredBlock = placementResolver.resolveHoveredBlock(occupied: occupiedBlocks) else { return }
		guard let cube = blockEntitiesByIndex[hoveredBlock] else { return }
		
		cube.removeFromParent()
		blockEntitiesByIndex.removeValue(forKey: hoveredBlock)
		blockColorsByIndex.removeValue(forKey: hoveredBlock)
		occupiedBlocks.remove(hoveredBlock)
	}
	
	func clearSelectedFace() {
		selectedFace = nil
		clearExtendPreview()
	}
	
	func updateExtendPreview(count: Int, delete: Bool) {
		guard let face = selectedFace, let anchor = sceneAnchor else {
			clearExtendPreview()
			return
		}
		
		// Remove existing preview entities beyond what we need
		while !extendPreviewEntities.isEmpty && extendPreviewEntities.count > count {
			extendPreviewEntities.removeLast().removeFromParent()
		}

		// Add more preview entities if needed
		while extendPreviewEntities.count < count {
			let preview = CubeFactory.makePlacementPreviewCube()
			anchor.addChild(preview)
			extendPreviewEntities.append(preview)
		}
		
		// Position all preview entities
		if delete {
			var current = face.blockIndex
			for i in 0..<count {
				extendPreviewEntities[i].position = GridAnchor.centerLocal(for: current)
				extendPreviewEntities[i].isEnabled = true
				current = GridIndex(
					x: current.x + face.direction.x,
					y: current.y + face.direction.y,
					z: current.z + face.direction.z
				)
			}
		} else {
			var current = GridIndex(
				x: face.blockIndex.x + face.direction.x,
				y: face.blockIndex.y + face.direction.y,
				z: face.blockIndex.z + face.direction.z
			)
			for i in 0..<count {
				guard i < extendPreviewEntities.count else { break }
				extendPreviewEntities[i].position = GridAnchor.centerLocal(for: current)
				extendPreviewEntities[i].isEnabled = true
				current = GridIndex(
					x: current.x + face.direction.x,
					y: current.y + face.direction.y,
					z: current.z + face.direction.z
				)
			}
		}
	}
	
	private func clearExtendPreview() {
		for entity in extendPreviewEntities {
			entity.removeFromParent()
		}
		extendPreviewEntities.removeAll()
	}
	
	func extendFromSelectedFace(count: Int, delete: Bool) {
		guard let face = selectedFace else { return }
		
		clearExtendPreview()
		
		if delete {
			var current = face.blockIndex
			for _ in 0..<count {
				if let cube = blockEntitiesByIndex[current] {
					cube.removeFromParent()
					blockEntitiesByIndex.removeValue(forKey: current)
					blockColorsByIndex.removeValue(forKey: current)
					occupiedBlocks.remove(current)
				}
				current = GridIndex(
					x: current.x + face.direction.x,
					y: current.y + face.direction.y,
					z: current.z + face.direction.z
				)
			}
		} else {
			var current = GridIndex(
				x: face.blockIndex.x + face.direction.x,
				y: face.blockIndex.y + face.direction.y,
				z: face.blockIndex.z + face.direction.z
			)
			for _ in 0..<count {
				if !occupiedBlocks.contains(current) {
					occupiedBlocks.insert(current)
					let cube = CubeFactory.makeCube(color: blockColor)
					cube.position = GridAnchor.centerLocal(for: current)
					blocksRoot.addChild(cube)
					blockEntitiesByIndex[current] = cube
					blockColorsByIndex[current] = blockColor
				}
				current = GridIndex(
					x: current.x + face.direction.x,
					y: current.y + face.direction.y,
					z: current.z + face.direction.z
				)
			}
		}
		
		selectedBlockIndex = nil
		updateAimState()
	}

	func teardown() {
		selectedBlockIndex = nil
		currentTarget = nil
		trackedPlaneIdentifier = nil
		gridOrigin = nil
		occupiedBlocks.removeAll()
		blockEntitiesByIndex.removeAll()
		blockColorsByIndex.removeAll()
		blocksRoot = Entity()
		placementPreviewEntity = nil
		isSessionReady = false
		loadingMessage = "Preparing AR..."
		selectedFace = nil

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
			let originalColor = blockColorsByIndex[old] ?? UIColor(white: 0.95, alpha: 1.0)
			CubeFactory.applyCubeColor(cube, color: originalColor)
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
		let preview = CubeFactory.makePlacementPreviewCube()
		preview.isEnabled = false
		sceneAnchor?.addChild(preview)
		placementPreviewEntity = preview
		return preview
	}
}
