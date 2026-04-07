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

	static func makeCube(color: UIColor = UIColor(white: 0.85, alpha: 1)) -> ModelEntity {
		let cube = ModelEntity(mesh: cubeMesh, materials: [cubeMaterial(color: color)])
		cube.generateCollisionShapes(recursive: false)
		return cube
	}

	static func makePlacementPreviewCube(color: UIColor = .white) -> ModelEntity {
		var material = SimpleMaterial()
		material.color = .init(tint: .white.withAlphaComponent(0.7))
		material.roughness = 0.1
		material.metallic = 0
		return ModelEntity(mesh: cubeMesh, materials: [material])
	}

	private static func cubeMaterial(color: UIColor) -> SimpleMaterial {
		SimpleMaterial(color: color, roughness: 0.32, isMetallic: false)
	}

	static func applyCubeColor(_ cube: ModelEntity, color: UIColor) {
		cube.model?.materials = [cubeMaterial(color: color)]
	}
}
