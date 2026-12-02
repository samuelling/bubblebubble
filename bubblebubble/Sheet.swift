import SceneKit
import UIKit
import simd

/// Triangle-strip "ribbons" for pencil strokes, collected into one mesh.
struct MeshBuffer {
    private(set) var vertices: [SCNVector3] = []
    private(set) var colors: [Float] = []
    private(set) var indices: [UInt32] = []

    var isEmpty: Bool { indices.isEmpty }

    /// `su` and `sv` are +1 or -1 and pick which way the drawing opens out from the corner.
    mutating func addRibbon(points: [SIMD2<Float>], widths: [Float], tone: Float, su: Float, sv: Float) {
        let n = points.count
        guard n >= 2, widths.count == n else { return }
        let base = UInt32(vertices.count)
        for i in 0..<n {
            let before = points[max(i - 1, 0)]
            let after = points[min(i + 1, n - 1)]
            var tangent = after - before
            let tangentLength = simd_length(tangent)
            tangent = tangentLength > 1e-9 ? tangent / tangentLength : SIMD2<Float>(1, 0)
            let side = SIMD2<Float>(-tangent.y, tangent.x) * (widths[i] * 0.5)
            let left = points[i] + side
            let right = points[i] - side
            vertices.append(SCNVector3(su * left.x, 0, sv * left.y))
            vertices.append(SCNVector3(su * right.x, 0, sv * right.y))
            colors.append(contentsOf: [tone, tone, tone, 1, tone, tone, tone, 1])
        }
        for i in 0..<(n - 1) {
            let k = base + UInt32(i) * 2
            indices.append(contentsOf: [k, k + 1, k + 2, k + 1, k + 3, k + 2])
        }
    }

    func geometry(material: SCNMaterial) -> SCNGeometry {
        let vertexSource = SCNGeometrySource(vertices: vertices)
        let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(
            data: colorData,
            semantic: .color,
            vectorCount: vertices.count,
            usesFloatComponents: true,
            componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<Float>.size * 4
        )
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [vertexSource, colorSource], elements: [element])
        geometry.materials = [material]
        return geometry
    }
}

/// The drawing itself: a flat sheet of pencil circles lying in the local XZ plane,
/// growing out of the local origin (the tapped corner).
final class Sheet {
    let root = SCNNode()

    private let guides = SCNNode()
    private let liveNode = SCNNode()
    private var chunkNode = SCNNode()
    private var chunk = MeshBuffer()
    private var chunkCircles = 0

    private let ink = SCNMaterial()
    private let guideInk = SCNMaterial()

    private var field = CircleField()
    private var current: Stroke?
    private var rest: Float = 0.012
    private let su: Float
    private let sv: Float

    private(set) var chalk = false
    private(set) var finished = false
    private(set) var count = 0

    /// Pencil-tip speed at 1x pace, in metres per second.
    private let tipSpeed: Float = 0.045
    private let circlesPerChunk = 60

    init(su: Float, sv: Float) {
        self.su = su
        self.sv = sv

        Sheet.configure(ink)
        Sheet.configure(guideInk)
        guideInk.diffuse.contents = UIColor(red: 0.96, green: 0.72, blue: 0.18, alpha: 1)
        guideInk.blendMode = .alpha
        guideInk.transparency = 0.85
        setChalk(false)

        chunkNode.renderingOrder = 100
        liveNode.renderingOrder = 101
        guides.renderingOrder = 102
        root.addChildNode(chunkNode)
        root.addChildNode(liveNode)
        root.addChildNode(guides)

        buildGuides()
        showGuides()
    }

    private static func configure(_ material: SCNMaterial) {
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = false
    }

    // MARK: Look

    func setChalk(_ on: Bool) {
        chalk = on
        if on {
            ink.diffuse.contents = UIColor(white: 0.97, alpha: 1)
            ink.blendMode = .alpha
            ink.transparency = 0.9
        } else {
            // Graphite darkens whatever is underneath it, so multiply against the camera image.
            ink.diffuse.contents = UIColor(white: 0.36, alpha: 1)
            ink.blendMode = .multiply
            ink.transparency = 0.99
        }
    }

    func setTwist(_ angle: Float) {
        root.eulerAngles = SCNVector3(0, angle, 0)
    }

    func setScale(_ scale: Float) {
        root.scale = SCNVector3(scale, scale, scale)
    }

    // MARK: Corner guides

    private func buildGuides() {
        var buffer = MeshBuffer()
        let length: Float = 0.16
        let width: Float = 0.0007
        buffer.addRibbon(
            points: [SIMD2<Float>(0, 0), SIMD2<Float>(length, 0)],
            widths: [width, width], tone: 1, su: su, sv: sv
        )
        buffer.addRibbon(
            points: [SIMD2<Float>(0, 0), SIMD2<Float>(0, length)],
            widths: [width, width], tone: 1, su: su, sv: sv
        )
        guides.geometry = buffer.geometry(material: guideInk)
    }

    /// Shows the two corner edges for a few seconds, then lets them fade.
    func showGuides() {
        guides.removeAction(forKey: "fade")
        guides.opacity = 1
        let fade = SCNAction.sequence([
            SCNAction.wait(duration: 5),
            SCNAction.fadeOut(duration: 1.5)
        ])
        guides.runAction(fade, forKey: "fade")
    }

    // MARK: Drawing

    /// Moves the pencil along by `seconds` of drawing time (already scaled by pace).
    func advance(by seconds: Float) {
        guard seconds > 0, !finished else { return }
        var budget = seconds * tipSpeed
        var passes = 0
        while budget > 0 && !finished && passes < 64 {
            passes += 1
            if rest > 0 {
                let used = min(rest, budget)
                rest -= used
                budget -= used
                continue
            }
            if current == nil {
                guard let circle = field.next() else {
                    finished = true
                    break
                }
                current = Stroke(circle: circle)
            }
            guard var stroke = current else { break }
            let remaining = stroke.length * (1 - stroke.progress)
            let used = min(remaining, budget)
            stroke.progress = min(1, stroke.progress + used / stroke.length)
            budget -= used
            if stroke.progress >= 0.9999 {
                commit(stroke)
                current = nil
                // Lift the pencil and move to the next spot.
                rest = Float.random(in: 0.006...0.02)
            } else {
                current = stroke
            }
        }
        updateLive()
    }

    private func commit(_ stroke: Stroke) {
        let ribbon = stroke.ribbon(upTo: 1)
        chunk.addRibbon(points: ribbon.points, widths: ribbon.widths, tone: stroke.tone, su: su, sv: sv)
        chunkNode.geometry = chunk.geometry(material: ink)
        chunkCircles += 1
        count += 1
        if chunkCircles >= circlesPerChunk {
            chunk = MeshBuffer()
            chunkCircles = 0
            let node = SCNNode()
            node.renderingOrder = 100
            root.addChildNode(node)
            chunkNode = node
        }
    }

    private func updateLive() {
        guard let stroke = current, stroke.progress > 0 else {
            liveNode.geometry = nil
            return
        }
        let ribbon = stroke.ribbon(upTo: stroke.progress)
        var buffer = MeshBuffer()
        buffer.addRibbon(points: ribbon.points, widths: ribbon.widths, tone: stroke.tone, su: su, sv: sv)
        liveNode.geometry = buffer.isEmpty ? nil : buffer.geometry(material: ink)
    }
}
