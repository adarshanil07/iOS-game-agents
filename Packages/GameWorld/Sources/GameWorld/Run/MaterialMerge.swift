// Owner: gameplay-engineer. Collapses a multi-material model into one mesh part with one palette-texture material.
import CoreGraphics
import RealityKit
import UIKit
import simd

enum MaterialMergeError: Error { case noGeometry(String), badMesh(String) }

/// A vehicle USDZ has about five meshes and five flat-colour materials (body, glass, tyres, lamps). Each costs a
/// draw call, so every one of up to 25 vehicles costs five. This rebuilds the model as ONE mesh with ONE material:
/// a tiny texture holds one pixel per original colour and every vertex points at its pixel's centre (bilinear
/// filtering never reaches a neighbour, and mip-maps are off). Same look, one draw per vehicle.
@MainActor
enum MaterialMerge {
    struct Merged {
        let entity: ModelEntity
        /// Number of distinct colours (pixels in the palette).
        let colourCount: Int
    }

    static func merge(_ template: Entity, name: String) async throws -> Merged {
        var parts: [ModelEntity] = []
        collect(template, into: &parts)
        var palette: [SIMD4<Float>] = []
        var positions: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], paletteIndex: [Int] = []
        var indices: [UInt32] = []

        for entity in parts {
            guard let model = entity.model else { continue }
            let entityMatrix = entity.transformMatrix(relativeTo: nil)
            let colours = model.materials.map(colour(of:))
            for (mesh, placement) in try placedModels(model.mesh.contents, name: name) {
                let matrix = entityMatrix * placement
                let linear = simd_float3x3(SIMD3(matrix.columns.0.x, matrix.columns.0.y, matrix.columns.0.z),
                                           SIMD3(matrix.columns.1.x, matrix.columns.1.y, matrix.columns.1.z),
                                           SIMD3(matrix.columns.2.x, matrix.columns.2.y, matrix.columns.2.z))
                let normalMatrix = linear.inverse.transpose
                for part in mesh.parts {
                    guard let tris = part.triangleIndices?.elements else { throw MaterialMergeError.badMesh(name) }
                    let source = part.positions.elements
                    let sourceNormals = part.normals?.elements
                    let rgba = colours.indices.contains(part.materialIndex) ? colours[part.materialIndex] : SIMD4<Float>(0.7, 0.7, 0.7, 1)
                    let slot: Int
                    if let found = palette.firstIndex(of: rgba) { slot = found } else { palette.append(rgba); slot = palette.count - 1 }
                    let base = UInt32(positions.count)
                    for (i, p) in source.enumerated() {
                        let world = matrix * SIMD4<Float>(p, 1)
                        positions.append(SIMD3(world.x, world.y, world.z))
                        let n = sourceNormals.map { $0[i] } ?? SIMD3<Float>(0, 1, 0)
                        let nn = normalMatrix * n
                        normals.append(simd_length(nn) > 1e-6 ? simd_normalize(nn) : SIMD3(0, 1, 0))
                        paletteIndex.append(slot)
                    }
                    indices.append(contentsOf: tris.map { $0 + base })
                }
            }
        }
        guard !positions.isEmpty, !indices.isEmpty else { throw MaterialMergeError.noGeometry(name) }

        let width = palette.count
        let uvs = paletteIndex.map { SIMD2<Float>((Float($0) + 0.5) / Float(width), 0.5) }
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        let mesh = try MeshResource.generate(from: [descriptor])

        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(texture: .init(try await paletteTexture(palette, name: name)))
        material.roughness = .init(floatLiteral: 0.7)
        material.metallic = .init(floatLiteral: 0)
        return Merged(entity: ModelEntity(mesh: mesh, materials: [material]), colourCount: width)
    }

    /// The mesh models a ModelComponent draws, each with its placement. A mesh with instances draws only those
    /// (each model at its instance transform, possibly several times); one without draws every model in place.
    static func placedModels(_ contents: MeshResource.Contents, name: String) throws -> [(MeshResource.Model, simd_float4x4)] {
        if contents.instances.isEmpty { return contents.models.map { ($0, matrix_identity_float4x4) } }
        let models = try resolve(Array(contents.instances), name: name) { contents.models[$0.model] }
        return zip(models, contents.instances).map { ($0, $1.transform) }
    }

    /// Looks every item up and throws `badMesh` if any is missing, so a dangling reference is never silently dropped.
    static func resolve<Item, Found>(_ items: [Item], name: String, lookup: (Item) -> Found?) throws -> [Found] {
        try items.map { item in
            guard let found = lookup(item) else { throw MaterialMergeError.badMesh(name) }
            return found
        }
    }

    private static func collect(_ entity: Entity, into list: inout [ModelEntity]) {
        if let model = entity as? ModelEntity, model.model != nil { list.append(model) }
        for child in entity.children { collect(child, into: &list) }
    }

    private static func colour(of material: any Material) -> SIMD4<Float> {
        let tint: UIColor
        if let m = material as? PhysicallyBasedMaterial { tint = m.baseColor.tint }
        else if let m = material as? UnlitMaterial { tint = m.color.tint }
        else if let m = material as? SimpleMaterial { tint = m.color.tint }
        else { tint = UIColor(white: 0.7, alpha: 1) }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        tint.getRed(&r, green: &g, blue: &b, alpha: &a)
        return SIMD4(Float(r), Float(g), Float(b), 1)
    }

    private static func paletteTexture(_ palette: [SIMD4<Float>], name: String) async throws -> TextureResource {
        var bytes: [UInt8] = []
        for c in palette {
            for v in [c.x, c.y, c.z, 1] { bytes.append(UInt8((max(0, min(1, v)) * 255).rounded())) }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: palette.count, height: 1, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: palette.count * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw MaterialMergeError.badMesh(name) }
        return try await TextureResource(image: image, withName: nil, options: .init(semantic: .color, mipmapsMode: .none))
    }
}
