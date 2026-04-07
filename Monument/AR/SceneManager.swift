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

/// Tracks line-draw stroke state for constrained block placement/deletion
struct LineStroke {
	var firstIndex: GridIndex?
	var direction: GridIndex?
	var placedIndices: [GridIndex] = []
	
	mutating func reset() {
		firstIndex = nil
		direction = nil
		placedIndices = []
	}
	
	func canExtend(to index: GridIndex) -> Bool {
		guard let dir = direction, let last = placedIndices.last else { return true }
		let delta = GridIndex(x: index.x - last.x, y: index.y - last.y, z: index.z - last.z)
		let isForward = delta.x == dir.x && delta.y == dir.y && delta.z == dir.z
		let isBackward = delta.x == -dir.x && delta.y == -dir.y && delta.z == -dir.z
		return isForward || isBackward
	}
	
	static func calculateDirection(from a: GridIndex, to b: GridIndex) -> GridIndex? {
		let dx = b.x - a.x
		let dy = b.y - a.y
		let dz = b.z - a.z
		let absDx = abs(dx), absDy = abs(dy), absDz = abs(dz)
		if absDx >= absDy && absDx >= absDz && dx != 0 {
			return GridIndex(x: dx > 0 ? 1 : -1, y: 0, z: 0)
		} else if absDy >= absDx && absDy >= absDz && dy != 0 {
			return GridIndex(x: 0, y: dy > 0 ? 1 : -1, z: 0)
		} else if dz != 0 {
			return GridIndex(x: 0, y: 0, z: dz > 0 ? 1 : -1)
		}
		return nil
	}
}

@Observable
final class SceneManager {
	private weak var arView: ARView?
	private let placementResolver = PlacementResolver()
	private let baseBlockColor = UIColor(white: 0.85, alpha: 1.0)
	private let selectedBlockColor = UIColor(red: 0.88, green: 0.58, blue: 0.58, alpha: 1.0)
	private let placementPreviewColor = UIColor.white

	private var gridOrigin: SIMD3<Float>?
	private var trackedPlaneIdentifier: UUID?
	private var sceneAnchor: AnchorEntity?
	private var blocksRoot = Entity()
	private var blockEntitiesByIndex: [GridIndex: ModelEntity] = [:]
	private var selectedBlockIndex: GridIndex?
	private var placementPreviewEntity: ModelEntity?

	private var occupiedBlocks: Set<GridIndex> = []
	private var currentTarget: PlacementTarget?
	private var lineStroke = LineStroke()
	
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
	
	// MARK: - Line Draw Actions
	
	func startLineStroke() {
		lineStroke.reset()
	}
	
	func continueLineStroke() {
		switch toolMode {
		case .add:
			lineAddBlock()
		case .delete:
			lineDeleteBlock()
		}
	}
	
	func endLineStroke() {
		lineStroke.reset()
	}
	
	private func lineAddBlock() {
		guard sceneAnchor != nil else { return }
		
		var targetIndex: GridIndex?
		
		if let target = currentTarget, !occupiedBlocks.contains(target.index) {
			if lineStroke.firstIndex == nil {
				targetIndex = target.index
			} else if lineStroke.direction == nil {
				targetIndex = target.index
			} else if lineStroke.canExtend(to: target.index) {
				targetIndex = target.index
			}
		} else if let dir = lineStroke.direction, let last = lineStroke.placedIndices.last {
			let nextIndex = GridIndex(x: last.x + dir.x, y: last.y + dir.y, z: last.z + dir.z)
			if !occupiedBlocks.contains(nextIndex) {
				targetIndex = nextIndex
			}
		}
		
		guard let index = targetIndex else { return }
		
		occupiedBlocks.insert(index)
		let cube = CubeFactory.makeCube(color: baseBlockColor)
		cube.position = GridAnchor.centerLocal(for: index)
		blocksRoot.addChild(cube)
		blockEntitiesByIndex[index] = cube
		
		if lineStroke.firstIndex == nil {
			lineStroke.firstIndex = index
		} else if lineStroke.direction == nil, let first = lineStroke.placedIndices.first {
			lineStroke.direction = LineStroke.calculateDirection(from: first, to: index)
		}
		lineStroke.placedIndices.append(index)
		
		updateAimState()
	}
	
	private func lineDeleteBlock() {
		guard let hoveredBlock = placementResolver.resolveHoveredBlock(occupied: occupiedBlocks) else { return }
		guard let cube = blockEntitiesByIndex[hoveredBlock] else { return }
		
		cube.removeFromParent()
		blockEntitiesByIndex.removeValue(forKey: hoveredBlock)
		occupiedBlocks.remove(hoveredBlock)
		
		updateAimState()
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
		lineStroke.reset()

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
