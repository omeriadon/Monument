//
//  PlacementResolver.swift
//  Monument
//
//  Created by Adon Omeri on 7/4/2026.
//

import ARKit
import RealityKit
import simd

struct PlacementTarget {
	let index: GridIndex
	let worldPosition: SIMD3<Float>
}

final class PlacementResolver {
	weak var arView: ARView?
	var gridOrigin: SIMD3<Float>?

	func resolveTarget(occupied: Set<GridIndex>) -> PlacementTarget? {
		guard let arView, let origin = finiteGridOrigin else { return nil }
		guard let ray = resolveLocalCrosshairRay(in: arView, origin: origin) else { return nil }

		if let hit = nearestBlockHit(
			localRayOrigin: ray.origin,
			localRayDirection: ray.direction,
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

		guard let floorTarget = resolveFloorTarget(localRayOrigin: ray.origin, localRayDirection: ray.direction) else {
			return nil
		}
		if occupied.contains(floorTarget) { return nil }
		return PlacementTarget(index: floorTarget, worldPosition: GridAnchor.centerWorld(for: floorTarget, origin: origin))
	}

	func resolveHoveredBlock(occupied: Set<GridIndex>) -> GridIndex? {
		guard let arView, let origin = finiteGridOrigin else { return nil }
		guard let ray = resolveLocalCrosshairRay(in: arView, origin: origin) else { return nil }
		return nearestBlockHit(
			localRayOrigin: ray.origin,
			localRayDirection: ray.direction,
			occupied: occupied
		)?.index
	}
	
	/// Returns the block hit and its face normal as a GridIndex direction
	func resolveBlockHitWithNormal(occupied: Set<GridIndex>) -> (index: GridIndex, normal: GridIndex)? {
		guard let arView, let origin = finiteGridOrigin else { return nil }
		guard let ray = resolveLocalCrosshairRay(in: arView, origin: origin) else { return nil }
		guard let hit = nearestBlockHit(
			localRayOrigin: ray.origin,
			localRayDirection: ray.direction,
			occupied: occupied
		) else { return nil }
		
		let normalIndex = GridIndex(
			x: Int(hit.normal.x.rounded()),
			y: Int(hit.normal.y.rounded()),
			z: Int(hit.normal.z.rounded())
		)
		return (index: hit.index, normal: normalIndex)
	}

	func resolveInitialGridOrigin() -> SIMD3<Float>? {
		guard let arView else { return nil }
		guard isReadyForRaycasts(in: arView) else { return nil }
		let point = crosshairPoint(in: arView)

		let queryModes: [ARRaycastQuery.Target] = [
			.existingPlaneGeometry,
			.existingPlaneInfinite,
			.estimatedPlane
		]

		for mode in queryModes {
			let results = arView.raycast(from: point, allowing: mode, alignment: .horizontal)
			for result in results {
				let origin = SIMD3<Float>(
					result.worldTransform.columns.3.x,
					result.worldTransform.columns.3.y,
					result.worldTransform.columns.3.z
				)
				if isFinite(origin) {
					return origin
				}
			}
		}

		return nil
	}

	private func crosshairPoint(in arView: ARView) -> CGPoint {
		return CGPoint(
			x: arView.bounds.midX,
			y: arView.bounds.midY
		)
	}

	private var finiteGridOrigin: SIMD3<Float>? {
		guard let gridOrigin, isFinite(gridOrigin) else { return nil }
		return gridOrigin
	}

	private func isReadyForRaycasts(in arView: ARView) -> Bool {
		guard arView.bounds.width > 0, arView.bounds.height > 0 else { return false }
		guard let frame = arView.session.currentFrame else { return false }
		guard case .normal = frame.camera.trackingState else { return false }
		return true
	}

	private func resolveLocalCrosshairRay(
		in arView: ARView,
		origin: SIMD3<Float>
	) -> (origin: SIMD3<Float>, direction: SIMD3<Float>)? {
		guard isReadyForRaycasts(in: arView) else { return nil }
		let center = crosshairPoint(in: arView)
		guard let ray = arView.ray(through: center) else { return nil }
		guard isFinite(ray.origin), isFinite(ray.direction) else { return nil }

		let localRayOrigin = GridAnchor.worldToLocal(ray.origin, origin: origin)
		let localRayDirection = GridAnchor.orientation.inverse.act(ray.direction)
		guard isFinite(localRayOrigin),
			  let normalizedDirection = finiteNormalized(localRayDirection) else {
			return nil
		}

		return (origin: localRayOrigin, direction: normalizedDirection)
	}

	private func finiteNormalized(_ vector: SIMD3<Float>) -> SIMD3<Float>? {
		guard isFinite(vector) else { return nil }
		let lengthSquared = simd_length_squared(vector)
		guard lengthSquared.isFinite, lengthSquared > 0.000001 else { return nil }
		let normalized = vector / sqrt(lengthSquared)
		return isFinite(normalized) ? normalized : nil
	}

	private func resolveFloorTarget(localRayOrigin: SIMD3<Float>, localRayDirection: SIMD3<Float>) -> GridIndex? {
		guard isFinite(localRayOrigin), isFinite(localRayDirection) else { return nil }
		let epsilon: Float = 0.0001
		guard abs(localRayDirection.y) > epsilon else { return nil }

		let t = -localRayOrigin.y / localRayDirection.y
		guard t.isFinite, t > 0 else { return nil }

		let hit = localRayOrigin + localRayDirection * t
		guard isFinite(hit) else { return nil }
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
		guard isFinite(origin), isFinite(direction) else { return nil }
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
		guard distance.isFinite, distance > 0, isFinite(enterNormal) else { return nil }
		return (distance: distance, normal: enterNormal)
	}

	private func isFinite(_ vector: SIMD3<Float>) -> Bool {
		vector.x.isFinite && vector.y.isFinite && vector.z.isFinite
	}
}
