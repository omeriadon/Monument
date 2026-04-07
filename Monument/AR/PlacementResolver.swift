//
//  PlacementResolver.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import ARKit
import RealityKit

struct PlacementTarget {
	let index: GridIndex
	let worldPosition: SIMD3<Float>
}

final class PlacementResolver {
	weak var arView: ARView?
	var gridOrigin: SIMD3<Float>?

	func resolveTarget(occupied: Set<GridIndex>) -> PlacementTarget? {
		guard let arView, let origin = gridOrigin else { return nil }
		let center = crosshairPoint(in: arView)
		guard let ray = arView.ray(through: center) else { return nil }

		let localRayOrigin = GridAnchor.worldToLocal(ray.origin, origin: origin)
		let localRayDirection = simd_normalize(GridAnchor.orientation.inverse.act(ray.direction))

		if let hit = nearestBlockHit(
			localRayOrigin: localRayOrigin,
			localRayDirection: localRayDirection,
			occupied: occupied
		) {
			let nx = Int(hit.normal.x.rounded())
			let ny = Int(hit.normal.y.rounded())
			let nz = Int(hit.normal.z.rounded())
			let adjacent = GridIndex(
				x: hit.index.x + nx,
				y: hit.index.y + ny,
				z: hit.index.z + nz
			)
			guard !occupied.contains(adjacent) else { return nil }
			return PlacementTarget(index: adjacent, worldPosition: GridAnchor.centerWorld(for: adjacent, origin: origin))
		}

		guard let floorTarget = resolveFloorTarget(localRayOrigin: localRayOrigin, localRayDirection: localRayDirection) else {
			return nil
		}
		if occupied.contains(floorTarget) { return nil }
		return PlacementTarget(index: floorTarget, worldPosition: GridAnchor.centerWorld(for: floorTarget, origin: origin))
	}

	func resolveHoveredBlock(occupied: Set<GridIndex>) -> GridIndex? {
		guard let arView, let origin = gridOrigin else { return nil }
		let center = crosshairPoint(in: arView)
		guard let ray = arView.ray(through: center) else { return nil }
		let localRayOrigin = GridAnchor.worldToLocal(ray.origin, origin: origin)
		let localRayDirection = simd_normalize(GridAnchor.orientation.inverse.act(ray.direction))
		return nearestBlockHit(
			localRayOrigin: localRayOrigin,
			localRayDirection: localRayDirection,
			occupied: occupied
		)?.index
	}
	
	/// Returns the block hit and its face normal as a GridIndex direction
	func resolveBlockHitWithNormal(occupied: Set<GridIndex>) -> (index: GridIndex, normal: GridIndex)? {
		guard let arView, let origin = gridOrigin else { return nil }
		let center = crosshairPoint(in: arView)
		guard let ray = arView.ray(through: center) else { return nil }
		let localRayOrigin = GridAnchor.worldToLocal(ray.origin, origin: origin)
		let localRayDirection = simd_normalize(GridAnchor.orientation.inverse.act(ray.direction))
		guard let hit = nearestBlockHit(
			localRayOrigin: localRayOrigin,
			localRayDirection: localRayDirection,
			occupied: occupied
		) else { return nil }
		
		let normalIndex = GridIndex(
			x: Int(hit.normal.x.rounded()),
			y: Int(hit.normal.y.rounded()),
			z: Int(hit.normal.z.rounded())
		)
		return (index: hit.index, normal: normalIndex)
	}

	private func crosshairPoint(in arView: ARView) -> CGPoint {
		let insets = arView.safeAreaInsets
		let minX = insets.left
		let maxX = arView.bounds.width - insets.right
		let minY = insets.top
		let maxY = arView.bounds.height - insets.bottom
		return CGPoint(
			x: (minX + maxX) * 0.5,
			y: (minY + maxY) * 0.5
		)
	}

	private func resolveFloorTarget(localRayOrigin: SIMD3<Float>, localRayDirection: SIMD3<Float>) -> GridIndex? {
		let epsilon: Float = 0.0001
		guard abs(localRayDirection.y) > epsilon else { return nil }

		let t = -localRayOrigin.y / localRayDirection.y
		guard t > 0 else { return nil }

		let hit = localRayOrigin + localRayDirection * t
		let x = Int(round(hit.x / GridAnchor.cellSize))
		let z = Int(round(hit.z / GridAnchor.cellSize))
		return GridIndex(x: x, y: 0, z: z)
	}

	private func nearestBlockHit(
		localRayOrigin: SIMD3<Float>,
		localRayDirection: SIMD3<Float>,
		occupied: Set<GridIndex>
	) -> (index: GridIndex, normal: SIMD3<Float>, distance: Float)? {
		var nearestDistance = Float.greatestFiniteMagnitude
		var nearestHit: (index: GridIndex, normal: SIMD3<Float>, distance: Float)?

		for index in occupied {
			let center = GridAnchor.centerLocal(for: index)
			let half = GridAnchor.cellSize * 0.5
			let boxMin = center - SIMD3<Float>(repeating: half)
			let boxMax = center + SIMD3<Float>(repeating: half)

			guard let hit = rayAABBIntersection(
				origin: localRayOrigin,
				direction: localRayDirection,
				boxMin: boxMin,
				boxMax: boxMax
			) else { continue }

			if hit.distance < nearestDistance {
				nearestDistance = hit.distance
				nearestHit = (index: index, normal: hit.normal, distance: hit.distance)
			}
		}
		return nearestHit
	}

	private func rayAABBIntersection(
		origin: SIMD3<Float>,
		direction: SIMD3<Float>,
		boxMin: SIMD3<Float>,
		boxMax: SIMD3<Float>
	) -> (distance: Float, normal: SIMD3<Float>)? {
		let epsilon: Float = 0.000001
		var tMin = -Float.greatestFiniteMagnitude
		var tMax = Float.greatestFiniteMagnitude
		var enterNormal = SIMD3<Float>(repeating: 0)

		for axis in 0 ..< 3 {
			let o = origin[axis]
			let d = direction[axis]
			let minV = boxMin[axis]
			let maxV = boxMax[axis]

			if abs(d) < epsilon {
				if o < minV || o > maxV { return nil }
				continue
			}

			let invD = 1 / d
			let t1 = (minV - o) * invD
			let t2 = (maxV - o) * invD
			let nearT = min(t1, t2)
			let farT = max(t1, t2)

			let axisNormal: SIMD3<Float>
			if axis == 0 {
				axisNormal = SIMD3<Float>(t1 < t2 ? -1 : 1, 0, 0)
			} else if axis == 1 {
				axisNormal = SIMD3<Float>(0, t1 < t2 ? -1 : 1, 0)
			} else {
				axisNormal = SIMD3<Float>(0, 0, t1 < t2 ? -1 : 1)
			}

			if nearT > tMin {
				tMin = nearT
				enterNormal = axisNormal
			}
			tMax = min(tMax, farT)
			if tMin > tMax { return nil }
		}

		let distance = tMin > 0 ? tMin : tMax
		if distance <= 0 { return nil }
		return (distance: distance, normal: enterNormal)
	}
}
