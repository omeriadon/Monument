//
//  CubeFactory.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import RealityKit
import UIKit

enum CubeFactory {
	private static let cubeMesh = MeshResource.generateBox(
		size: GridAnchor.cubeSize,
		cornerRadius: GridAnchor.cubeSize * 0.1
	)

	static func makeCube(style: BlockStyle) -> ModelEntity {
		let cube = ModelEntity(mesh: cubeMesh, materials: [cubeMaterial(style: style, isSelected: false)])
		cube.generateCollisionShapes(recursive: false)
		return cube
	}

	static func makePlacementPreviewCube(style: BlockStyle) -> ModelEntity {
		let material = previewMaterial(style: style)
		return ModelEntity(mesh: cubeMesh, materials: [material])
	}

	static func applyCubeStyle(_ cube: ModelEntity, style: BlockStyle, isSelected: Bool) {
		cube.model?.materials = [cubeMaterial(style: style, isSelected: isSelected)]
	}

	static func applyPlacementPreviewStyle(_ cube: ModelEntity, style: BlockStyle) {
		cube.model?.materials = [previewMaterial(style: style)]
	}

	private static func cubeMaterial(style: BlockStyle, isSelected: Bool) -> PhysicallyBasedMaterial {
		var material = PhysicallyBasedMaterial()
		let baseColor = isSelected ? style.color.selectionUIColor : style.color.uiColor

		material.baseColor = .init(tint: baseColor)
		material.roughness = style.finish == .metallic ? 0.18 : 0.72
		material.metallic = style.finish == .metallic ? 0.92 : 0.06
		material.emissiveColor = .init(color: isSelected ? baseColor.withAlphaComponent(0.18) : .clear)
		material.emissiveIntensity = isSelected ? 0.28 : 0

		return material
	}

	private static func previewMaterial(style: BlockStyle) -> PhysicallyBasedMaterial {
		var material = PhysicallyBasedMaterial()
		let tint = style.color.uiColor.withAlphaComponent(0.55)
		material.baseColor = .init(tint: tint)
		material.roughness = style.finish == .metallic ? 0.22 : 0.78
		material.metallic = style.finish == .metallic ? 0.75 : 0.0
		material.blending = .transparent(opacity: 0.45)
		material.emissiveColor = .init(color: tint)
		material.emissiveIntensity = 0.06
		return material
	}
}
