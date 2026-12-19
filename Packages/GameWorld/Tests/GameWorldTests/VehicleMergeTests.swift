// Owner: gameplay-engineer. The merged one-draw vehicle must be the same shape as the USDZ it came from.
import CoreContracts
import Foundation
import RealityKit
import Testing
import WorldAssets
import simd
@testable import GameWorld

@MainActor
private func models(of entity: Entity) -> [ModelEntity] {
    var found: [ModelEntity] = []
    func walk(_ e: Entity) {
        if let m = e as? ModelEntity, m.model != nil { found.append(m) }
        for c in e.children { walk(c) }
    }
    walk(entity)
    return found
}

/// Triangles actually drawn, with instances counted (a model instanced twice draws twice).
@MainActor
private func drawnTriangles(_ entity: Entity) -> Int {
    models(of: entity).reduce(0) { total, e in
        total + MaterialMerge.placedModels(e.model!.mesh.contents).reduce(0) { sum, placed in
            sum + placed.0.parts.reduce(0) { $0 + ($1.triangleIndices?.elements.count ?? 0) / 3 }
        }
    }
}

@MainActor
@Suite struct VehicleMergeTests {
    @Test("every vehicle model keeps its bounds and triangle count (instances counted) when merged to one draw")
    func mergedMatchesOriginal() async throws {
        for name in SceneModels.vehicleAssets {
            let original = try await Entity(named: name, in: WorldAssets.bundle)
            let merged = try await MaterialMerge.merge(original, name: name).entity
            let a = original.visualBounds(relativeTo: nil), b = merged.visualBounds(relativeTo: nil)
            #expect(simd_length(a.min - b.min) < 0.01 && simd_length(a.max - b.max) < 0.01, "\(name) bounds")
            #expect(drawnTriangles(original) == drawnTriangles(merged), "\(name) triangles")
            #expect(drawnTriangles(merged) > 0, "\(name) empty")
        }
    }

    @Test("car_nippy has tyre-coloured geometry at all four wheel corners")
    func nippyWheelsAtCorners() async throws {
        let original = try await Entity(named: "car_nippy", in: WorldAssets.bundle)
        let merged = try await MaterialMerge.merge(original, name: "car_nippy").entity
        let part = try #require(merged.model?.mesh.contents.models.first?.parts.first)
        let positions = part.positions.elements
        let uvs = try #require(part.textureCoordinates?.elements)
        // Palette slots are in first-seen order, so the tyre pixel is the one whose original colour is near-black
        // and whose vertices reach the ground. Find the slot with the lowest vertices.
        var lowest: [Float: Float] = [:]
        for (p, uv) in zip(positions, uvs) { lowest[uv.x] = min(lowest[uv.x] ?? .infinity, p.y) }
        let tyreSlot = try #require(lowest.min { $0.value < $1.value }?.key)
        let tyre = zip(positions, uvs).filter { $0.1.x == tyreSlot }.map(\.0)
        let box = original.visualBounds(relativeTo: nil)
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                let corner = SIMD3<Float>(sx * (box.extents.x / 2 - 0.1), 0.2, sz * (box.extents.z / 2 - 0.5))
                let near = tyre.contains { abs($0.x - corner.x) < 0.25 && abs($0.y - corner.y) < 0.35 && abs($0.z - corner.z) < 0.5 }
                #expect(near, "no tyre geometry near corner \(sx) \(sz)")
            }
        }
    }

    @Test("a vehicle on a ramp is pitched to the gradient, so its wheels sit on the surface")
    func pitchFollowsRamp() {
        let flat = VehicleSync.pitch(Pose(position: [0, 0, 0], yaw: 0), Pose(position: [0, 0, -1], yaw: 0))
        #expect(abs(flat.angle) < 1e-6)
        let up = VehicleSync.pitch(Pose(position: [0, 0, 0], yaw: 0), Pose(position: [0, 0.1, -1], yaw: 0))
        let nose = up.act(SIMD3<Float>(0, 0, -1))
        #expect(nose.y > 0.09 && nose.y < 0.1)
        let still = VehicleSync.pitch(Pose(position: [0, 0, 0], yaw: 0), Pose(position: [0, 5, 0], yaw: 0))
        #expect(abs(still.angle) < 1e-6)
    }
}
