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
		cornerRadius: GridAnchor.cubeSize * 0.08
	)

	static func makeCube(color: UIColor = UIColor(white: 0.8, alpha: 1)) -> ModelEntity {
		let cube = ModelEntity(mesh: cubeMesh, materials: [cubeMaterial(color: color)])
		cube.generateCollisionShapes(recursive: false)
		return cube
	}

	static func makePlacementPreviewCube() -> ModelEntity {
		var material = UnlitMaterial(color: .white.withAlphaComponent(0.8))
		material.blending = .transparent(opacity: 0.8)
		return ModelEntity(mesh: cubeMesh, materials: [material])
	}

	private static func cubeMaterial(color: UIColor) -> PhysicallyBasedMaterial {
		var material = PhysicallyBasedMaterial()

		material.baseColor = PhysicallyBasedMaterial.BaseColor(tint: color)

		material.emissiveColor = .init(color: .white.withAlphaComponent(0.5))
		material.emissiveIntensity = 0.2

		material.roughness = 1.0
		material.metallic = 0.0

		return material
	}

	static func applyCubeColor(_ cube: ModelEntity, color: UIColor) {
		cube.model?.materials = [cubeMaterial(color: color)]
	}
}
