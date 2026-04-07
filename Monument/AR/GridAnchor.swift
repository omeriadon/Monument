//
//  GridAnchor.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import ARKit
import simd

struct GridIndex: Hashable {
	let x: Int
	let y: Int
	let z: Int
}

enum GridAnchor {
	static let cellSize: Float = 0.12
	static let cubeSize: Float = cellSize

	/// Keep the grid world-aligned for stable "Minecraft-like" block precision.
	static let orientation: simd_quatf = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 1, 0))

	static func worldToLocal(_ world: SIMD3<Float>, origin: SIMD3<Float>) -> SIMD3<Float> {
		orientation.inverse.act(world - origin)
	}

	static func localToWorld(_ local: SIMD3<Float>, origin: SIMD3<Float>) -> SIMD3<Float> {
		orientation.act(local) + origin
	}

	static func centerLocal(for index: GridIndex) -> SIMD3<Float> {
		SIMD3<Float>(
			Float(index.x) * cellSize,
			(Float(index.y) + 0.5) * cellSize,
			Float(index.z) * cellSize
		)
	}

	static func centerWorld(for index: GridIndex, origin: SIMD3<Float>) -> SIMD3<Float> {
		localToWorld(centerLocal(for: index), origin: origin)
	}
}
