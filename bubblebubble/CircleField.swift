import Foundation
import simd

/// One pencil circle, in metres, in the drawing's own flat coordinates.
/// The corner the drawing grows from is (0, 0); everything lives in x >= 0, y >= 0.
struct Circle {
    var x: Float
    var y: Float
    var r: Float
}

/// Decides where each new circle goes: snug against circles already drawn,
/// never overlapping, always as close to the corner as it can get. That is
/// what makes the colony creep outward from the corner.
struct CircleField {
    private(set) var circles: [Circle] = []
    var maxReach: Float = 0.65
    var maxCount = 3200

    mutating func next() -> Circle? {
        if circles.count >= maxCount { return nil }
        if circles.isEmpty {
            let r = Float.random(in: 0.0035...0.0055)
            let first = Circle(x: r + 0.003, y: r + 0.003, r: r)
            circles.append(first)
            return first
        }
        for _ in 0..<12 {
            if let candidate = bestCandidate() {
                circles.append(candidate)
                return candidate
            }
        }
        return nil
    }

    private func bestCandidate() -> Circle? {
        var best: Circle?
        var bestScore = Float.greatestFiniteMagnitude
        let n = circles.count
        for _ in 0..<70 {
            let useRecent = n > 120 && Float.random(in: 0..<1) < 0.7
            let index = useRecent ? n - 1 - Int.random(in: 0..<120) : Int.random(in: 0..<n)
            let parent = circles[index]
            // Mostly small, now and then a bigger one: 2 mm to 8.5 mm radius.
            let r = 0.002 + powf(Float.random(in: 0..<1), 1.8) * 0.0065
            let gap = Float.random(in: 0.0007...0.0016)
            let angle = Float.random(in: 0..<(2 * Float.pi))
            let distance = parent.r + r + gap
            let x = parent.x + cosf(angle) * distance
            let y = parent.y + sinf(angle) * distance
            if x - r < 0.0015 || y - r < 0.0015 { continue }
            let reach = (x * x + y * y).squareRoot()
            if reach + r > maxReach { continue }
            var clear = true
            for c in circles {
                let dx = c.x - x
                let dy = c.y - y
                let minimum = c.r + r + 0.0006
                if dx * dx + dy * dy < minimum * minimum {
                    clear = false
                    break
                }
            }
            if !clear { continue }
            let score = reach + Float.random(in: 0..<0.012)
            if score < bestScore {
                bestScore = score
                best = Circle(x: x, y: y, r: r)
            }
        }
        return best
    }
}

/// How one circle is actually drawn by hand: a slightly lumpy loop that drifts
/// a little and overshoots its own starting point, with the pencil pressing
/// down at the start and lifting at the end.
struct Stroke {
    let circle: Circle
    let startAngle: Float
    let sweep: Float
    let wobble1: Float
    let wobble2: Float
    let phase1: Float
    let phase2: Float
    let phase3: Float
    let drift: Float
    let width: Float
    let tone: Float
    let length: Float
    let segments: Int
    var progress: Float = 0

    init(circle: Circle) {
        let sweepAngle = 2 * Float.pi + Float.random(in: 0.15...0.65)
        let pathLength = sweepAngle * circle.r
        self.circle = circle
        self.startAngle = -Float.pi / 2 + Float.random(in: -0.6...0.6)
        self.sweep = sweepAngle
        self.wobble1 = Float.random(in: -0.04...0.04)
        self.wobble2 = Float.random(in: -0.03...0.03)
        self.phase1 = Float.random(in: 0..<(2 * Float.pi))
        self.phase2 = Float.random(in: 0..<(2 * Float.pi))
        self.phase3 = Float.random(in: 0..<(2 * Float.pi))
        self.drift = Float.random(in: -0.07...0.07) * circle.r
        self.width = Float.random(in: 0.00042...0.00062)
        self.tone = Float.random(in: 0.72...1.0)
        self.length = pathLength
        self.segments = max(28, Int(pathLength / 0.0005))
    }

    func point(_ u: Float) -> SIMD2<Float> {
        let a = startAngle - u * sweep
        let radius = circle.r * (1 + wobble1 * sinf(a + phase1) + wobble2 * sinf(2 * a + phase2)) + drift * u
        return SIMD2<Float>(circle.x + cosf(a) * radius, circle.y + sinf(a) * radius)
    }

    func widthAt(_ u: Float) -> Float {
        let pressure = 0.84 + 0.16 * sinf(u * 7 + phase3)
        let landing = min(1, 0.4 + u * 14)
        let lifting = min(1, 0.4 + (1 - u) * 14)
        return width * pressure * landing * lifting
    }

    /// The stroke's centre line and width from its start up to `amount` (0...1).
    func ribbon(upTo amount: Float) -> (points: [SIMD2<Float>], widths: [Float]) {
        let clamped = min(max(amount, 0), 1)
        let whole = Int((clamped * Float(segments)).rounded(.down))
        var points: [SIMD2<Float>] = []
        var widths: [Float] = []
        points.reserveCapacity(whole + 2)
        widths.reserveCapacity(whole + 2)
        for i in 0...whole {
            let u = Float(i) / Float(segments)
            points.append(point(u))
            widths.append(widthAt(u))
        }
        let lastU = Float(whole) / Float(segments)
        if clamped - lastU > 0.0001 {
            points.append(point(clamped))
            widths.append(widthAt(clamped))
        }
        return (points, widths)
    }
}
