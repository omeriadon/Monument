//
//  WorldState.swift
//  Monument
//
//  Created by Codex on 8/4/2026.
//

import ARKit
import Foundation
import Observation
import RealityKit
import SwiftUI
import UIKit

enum BlockToolMode: String, CaseIterable, Identifiable, Codable {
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

enum CubeFinish: String, CaseIterable, Identifiable, Codable {
	case matte
	case metallic

	var id: Self {
		self
	}

	var title: String {
		switch self {
		case .matte:
			"Matte"
		case .metallic:
			"Metallic"
		}
	}
}

struct BlockStyle: Codable, Hashable {
	var color: BlockColor
	var finish: CubeFinish
}

struct SavedBlock: Codable, Hashable {
	let x: Int
	let y: Int
	let z: Int
	let color: BlockColor
	let finish: CubeFinish
}

struct WorldSnapshot: Codable {
	let version: Int
	let savedAt: Date
	let selectedColor: BlockColor
	let selectedFinish: CubeFinish
	let toolMode: BlockToolMode
	let blocks: [SavedBlock]
}

struct SelectedFace {
	let blockIndex: GridIndex
	let direction: GridIndex
}

@Observable
@MainActor
final class WorldState {
	static let saveKey = "com.omeriadon.Monument.worldSnapshot"

	@ObservationIgnored private weak var arView: ARView?
	@ObservationIgnored private let placementResolver = PlacementResolver()
	@ObservationIgnored private var gridOrigin: SIMD3<Float>?
	@ObservationIgnored private var sceneAnchor: AnchorEntity?
	@ObservationIgnored private var blocksRoot = Entity()
	@ObservationIgnored private var blockEntitiesByIndex: [GridIndex: ModelEntity] = [:]
	@ObservationIgnored private var blockStylesByIndex: [GridIndex: BlockStyle] = [:]
	@ObservationIgnored private var occupiedBlocks: Set<GridIndex> = []
	@ObservationIgnored private var placementPreviewEntity: ModelEntity?
	@ObservationIgnored private var extendPreviewEntities: [ModelEntity] = []
	@ObservationIgnored private var isAimSuspended = false
	@ObservationIgnored private var currentFaceHit: (index: GridIndex, normal: GridIndex)?
	@ObservationIgnored private var selectedFace: SelectedFace?

	var toolMode: BlockToolMode = .add
	var selectedColor: BlockColor = .white
	var selectedFinish: CubeFinish = .matte
	var currentTarget: PlacementTarget?
	var selectedBlockIndex: GridIndex?
	var canSelectFace = false
	var hasUnsavedChanges = false

	init() {
		loadSnapshotIfAvailable()
	}

	var isSceneReady: Bool {
		sceneAnchor != nil
	}

	var canPerformPrimaryAction: Bool {
		guard isSceneReady, !isAimSuspended else { return false }
		switch toolMode {
		case .add:
			return currentTarget != nil
		case .delete:
			return selectedBlockIndex != nil
		}
	}

	var currentPlacementStyle: BlockStyle {
		BlockStyle(color: selectedColor, finish: selectedFinish)
	}

	func attachARView(_ view: ARView) {
		arView = view
		placementResolver.arView = view
	}

	func attemptGridOriginAcquisition() {
		guard gridOrigin == nil else { return }
		guard let origin = placementResolver.resolveInitialGridOrigin() else { return }
		setGridOrigin(origin)
	}

	func updatePlane(_ planeAnchor: ARPlaneAnchor) {
		guard gridOrigin == nil else { return }
		let origin = SIMD3<Float>(
			planeAnchor.transform.columns.3.x,
			planeAnchor.transform.columns.3.y,
			planeAnchor.transform.columns.3.z
		)
		guard isFinite(origin) else { return }
		setGridOrigin(origin)
	}

	func setToolMode(_ newMode: BlockToolMode) {
		guard toolMode != newMode else { return }
		toolMode = newMode
		clearSelectedFace()
		refreshAimState()
	}

	func setPlacementColor(_ color: BlockColor) {
		selectedColor = color
		updatePlacementPreviewStyle()
		updateExtendPreviewStyle()
	}

	func setPlacementFinish(_ finish: CubeFinish) {
		selectedFinish = finish
		updatePlacementPreviewStyle()
		updateExtendPreviewStyle()
	}

	func refreshAimState() {
		guard sceneAnchor != nil, !isAimSuspended else {
			clearAimState()
			return
		}

		currentTarget = placementResolver.resolveTarget(occupied: occupiedBlocks)
		let hoveredBlock = placementResolver.resolveHoveredBlock(occupied: occupiedBlocks)
		currentFaceHit = placementResolver.resolveBlockHitWithNormal(occupied: occupiedBlocks)
		canSelectFace = currentFaceHit != nil

		switch toolMode {
		case .add:
			updateSelectedBlock(nil)
			updatePlacementPreview(for: currentTarget)
		case .delete:
			hidePlacementPreview()
			updateSelectedBlock(hoveredBlock)
		}
	}

	func suspendAim() {
		isAimSuspended = true
		clearAimState()
	}

	func resumeAim() {
		isAimSuspended = false
		refreshAimState()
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

		insertBlock(at: target.index, style: currentPlacementStyle)
		refreshAimState()
	}

	func deleteSelectedBlock() {
		guard toolMode == .delete else { return }
		guard let selectedBlockIndex else { return }
		removeBlock(at: selectedBlockIndex)
		refreshAimState()
	}

	func eraseBlockAtCrosshair() {
		guard let hoveredBlock = placementResolver.resolveHoveredBlock(occupied: occupiedBlocks) else { return }
		removeBlock(at: hoveredBlock)
		refreshAimState()
	}

	@discardableResult
	func selectFaceAtCrosshair() -> Bool {
		let hit = currentFaceHit ?? placementResolver.resolveBlockHitWithNormal(occupied: occupiedBlocks)
		guard let hit else { return false }
		selectedFace = SelectedFace(blockIndex: hit.index, direction: hit.normal)
		return true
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

		while !extendPreviewEntities.isEmpty && extendPreviewEntities.count > count {
			extendPreviewEntities.removeLast().removeFromParent()
		}

		while extendPreviewEntities.count < count {
			let preview = CubeFactory.makePlacementPreviewCube(style: currentPlacementStyle)
			anchor.addChild(preview)
			extendPreviewEntities.append(preview)
		}

		if delete {
			var current = face.blockIndex
			for index in 0..<count {
				let preview = extendPreviewEntities[index]
				CubeFactory.applyPlacementPreviewStyle(preview, style: currentPlacementStyle)
				preview.position = GridAnchor.centerLocal(for: current)
				preview.isEnabled = true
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
			for index in 0..<count {
				let preview = extendPreviewEntities[index]
				CubeFactory.applyPlacementPreviewStyle(preview, style: currentPlacementStyle)
				preview.position = GridAnchor.centerLocal(for: current)
				preview.isEnabled = true
				current = GridIndex(
					x: current.x + face.direction.x,
					y: current.y + face.direction.y,
					z: current.z + face.direction.z
				)
			}
		}
	}

	func extendFromSelectedFace(count: Int, delete: Bool) {
		guard let face = selectedFace else { return }

		clearExtendPreview()

		if delete {
			var current = face.blockIndex
			for _ in 0..<count {
				removeBlock(at: current)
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
					insertBlock(at: current, style: currentPlacementStyle)
				}
				current = GridIndex(
					x: current.x + face.direction.x,
					y: current.y + face.direction.y,
					z: current.z + face.direction.z
				)
			}
		}

		selectedBlockIndex = nil
		refreshAimState()
	}

	@discardableResult
	func saveSnapshot() -> Bool {
		let snapshot = WorldSnapshot(
			version: 1,
			savedAt: .now,
			selectedColor: selectedColor,
			selectedFinish: selectedFinish,
			toolMode: toolMode,
			blocks: savedBlocks()
		)

		do {
			let encoder = JSONEncoder()
			encoder.outputFormatting = [.sortedKeys]
			let data = try encoder.encode(snapshot)
			UserDefaults.standard.set(data, forKey: Self.saveKey)
			hasUnsavedChanges = false
			return true
		} catch {
			return false
		}
	}

	func teardown() {
		clearExtendPreview()
		placementPreviewEntity?.removeFromParent()
		placementPreviewEntity = nil
		blockEntitiesByIndex.values.forEach { $0.removeFromParent() }
		blockEntitiesByIndex.removeAll()
		blockStylesByIndex.removeAll()
		occupiedBlocks.removeAll()
		currentTarget = nil
		currentFaceHit = nil
		canSelectFace = false
		selectedBlockIndex = nil
		selectedFace = nil
		gridOrigin = nil
		isAimSuspended = false
		hasUnsavedChanges = false
		blocksRoot = Entity()

		if let sceneAnchor {
			sceneAnchor.removeFromParent()
		}
		sceneAnchor = nil

		arView = nil
		placementResolver.arView = nil
		placementResolver.gridOrigin = nil
	}

	private func setGridOrigin(_ origin: SIMD3<Float>) {
		guard isFinite(origin) else { return }
		gridOrigin = origin
		placementResolver.gridOrigin = origin
		createRootAnchorIfNeeded(origin: origin)
		refreshAimState()
	}

	private func createRootAnchorIfNeeded(origin: SIMD3<Float>) {
		guard sceneAnchor == nil, let arView else { return }
		guard isFinite(origin) else { return }
		let anchor = AnchorEntity(world: origin)
		anchor.orientation = GridAnchor.orientation
		anchor.addChild(blocksRoot)
		arView.scene.addAnchor(anchor)
		sceneAnchor = anchor
	}

	private func isFinite(_ vector: SIMD3<Float>) -> Bool {
		vector.x.isFinite && vector.y.isFinite && vector.z.isFinite
	}

	private func insertBlock(at index: GridIndex, style: BlockStyle) {
		occupiedBlocks.insert(index)
		let cube = CubeFactory.makeCube(style: style)
		cube.position = GridAnchor.centerLocal(for: index)
		blocksRoot.addChild(cube)
		blockEntitiesByIndex[index] = cube
		blockStylesByIndex[index] = style
		hasUnsavedChanges = true
	}

	private func removeBlock(at index: GridIndex) {
		guard let cube = blockEntitiesByIndex[index] else { return }
		cube.removeFromParent()
		blockEntitiesByIndex.removeValue(forKey: index)
		blockStylesByIndex.removeValue(forKey: index)
		occupiedBlocks.remove(index)
		if selectedBlockIndex == index {
			selectedBlockIndex = nil
		}
		hasUnsavedChanges = true
	}

	private func clearAimState() {
		currentTarget = nil
		currentFaceHit = nil
		canSelectFace = false
		updateSelectedBlock(nil)
		hidePlacementPreview()
		clearSelectedFace()
	}

	private func updateSelectedBlock(_ newSelected: GridIndex?) {
		if selectedBlockIndex == newSelected { return }

		if let old = selectedBlockIndex,
		   let cube = blockEntitiesByIndex[old],
		   let style = blockStylesByIndex[old] {
			CubeFactory.applyCubeStyle(cube, style: style, isSelected: false)
		}

		selectedBlockIndex = newSelected

		if let selected = selectedBlockIndex,
		   let cube = blockEntitiesByIndex[selected],
		   let style = blockStylesByIndex[selected] {
			CubeFactory.applyCubeStyle(cube, style: style, isSelected: true)
		}
	}

	private func updatePlacementPreview(for target: PlacementTarget?) {
		guard let target else {
			hidePlacementPreview()
			return
		}

		let preview = ensurePlacementPreview()
		CubeFactory.applyPlacementPreviewStyle(preview, style: currentPlacementStyle)
		preview.isEnabled = true
		preview.position = GridAnchor.centerLocal(for: target.index)
	}

	private func updatePlacementPreviewStyle() {
		guard let preview = placementPreviewEntity else { return }
		CubeFactory.applyPlacementPreviewStyle(preview, style: currentPlacementStyle)
	}

	private func updateExtendPreviewStyle() {
		for preview in extendPreviewEntities {
			CubeFactory.applyPlacementPreviewStyle(preview, style: currentPlacementStyle)
		}
	}

	private func hidePlacementPreview() {
		placementPreviewEntity?.isEnabled = false
	}

	private func ensurePlacementPreview() -> ModelEntity {
		if let placementPreviewEntity { return placementPreviewEntity }
		let preview = CubeFactory.makePlacementPreviewCube(style: currentPlacementStyle)
		preview.isEnabled = false
		sceneAnchor?.addChild(preview)
		placementPreviewEntity = preview
		return preview
	}

	private func clearExtendPreview() {
		for entity in extendPreviewEntities {
			entity.removeFromParent()
		}
		extendPreviewEntities.removeAll()
	}

	private func savedBlocks() -> [SavedBlock] {
		blockStylesByIndex
			.sorted { lhs, rhs in
				if lhs.key.y != rhs.key.y { return lhs.key.y < rhs.key.y }
				if lhs.key.x != rhs.key.x { return lhs.key.x < rhs.key.x }
				return lhs.key.z < rhs.key.z
			}
			.map { item in
				SavedBlock(
					x: item.key.x,
					y: item.key.y,
					z: item.key.z,
					color: item.value.color,
					finish: item.value.finish
				)
			}
	}

	private func loadSnapshotIfAvailable() {
		guard let data = UserDefaults.standard.data(forKey: Self.saveKey) else { return }
		guard let snapshot = try? JSONDecoder().decode(WorldSnapshot.self, from: data) else { return }

		selectedColor = snapshot.selectedColor
		selectedFinish = snapshot.selectedFinish
		toolMode = snapshot.toolMode
		hasUnsavedChanges = false

		for block in snapshot.blocks {
			let index = GridIndex(x: block.x, y: block.y, z: block.z)
			let style = BlockStyle(color: block.color, finish: block.finish)
			let cube = CubeFactory.makeCube(style: style)
			cube.position = GridAnchor.centerLocal(for: index)
			blocksRoot.addChild(cube)
			occupiedBlocks.insert(index)
			blockEntitiesByIndex[index] = cube
			blockStylesByIndex[index] = style
		}
	}
}
