import Foundation
import CoreGraphics

struct SnowSurface {
    let id: Int
    var frame: CGRect
    var isDock = false
}

struct SnowParticle {
    var x: CGFloat
    var y: CGFloat
    var radius: CGFloat = 2
    var fallSpeed: CGFloat = 60
    var support: Int? = nil
    var offset: CGFloat = 0
    var height: CGFloat = 0
    var released = false
}

struct ShakeTracker {
    private var lastDirection: CGFloat = 0
    private var lastTurn: TimeInterval = -10
    private var turns = 0
    mutating func moved(dx: CGFloat, now: TimeInterval) -> Bool {
        guard abs(dx) >= 9 else { return false }
        let direction: CGFloat = dx > 0 ? 1 : -1
        if now - lastTurn > 0.65 { turns = 0 }
        if lastDirection != 0 && direction != lastDirection {
            turns += 1
            lastTurn = now
        }
        lastDirection = direction
        if turns >= 2 { turns = 0; return true }
        return false
    }
}

final class SnowPhysics {
    var particles: [SnowParticle] = []
    private(set) var surfaces: [SnowSurface] = []
    private var shakes: [Int: ShakeTracker] = [:]
    let bounds: CGRect
    init(bounds: CGRect) { self.bounds = bounds }

    func updateSurfaces(_ next: [SnowSurface], now: TimeInterval) {
        let previous = Dictionary(uniqueKeysWithValues: surfaces.map { ($0.id, $0) })
        let current = Dictionary(uniqueKeysWithValues: next.map { ($0.id, $0) })
        var shaken = Set<Int>()
        for surface in next where !surface.isDock {
            if let old = previous[surface.id] {
                var tracker = shakes[surface.id] ?? ShakeTracker()
                if tracker.moved(dx: surface.frame.minX - old.frame.minX, now: now) { shaken.insert(surface.id) }
                shakes[surface.id] = tracker
            }
        }
        shakes = shakes.filter { current[$0.key] != nil }
        for i in particles.indices {
            guard let id = particles[i].support else { continue }
            guard let surface = current[id], !shaken.contains(id), particles[i].offset < surface.frame.width else {
                particles[i].support = nil
                particles[i].released = true
                particles[i].fallSpeed = max(100, particles[i].fallSpeed)
                continue
            }
            particles[i].x = surface.frame.minX + particles[i].offset
            particles[i].y = surface.frame.maxY + particles[i].height
        }
        surfaces = next
    }

    func isExposed(_ surface: SnowSurface, x: CGFloat) -> Bool {
        if surface.isDock { return true }
        // Window-list order is front to back. Hide covered rear-window ledges.
        for front in surfaces {
            if front.id == surface.id { return true }
            if front.frame.contains(CGPoint(x: x, y: surface.frame.maxY + 1)) { return false }
        }
        return true
    }

    func step(dt: CGFloat, wind: CGFloat, cursor: CGPoint?, previousCursor: CGPoint?) {
        // One small height bucket per ledge segment keeps piles bounded and collision work linear.
        var heights: [Int: [Int: CGFloat]] = [:]
        for p in particles {
            if let id = p.support {
                let bucket = Int(p.offset / 6)
                heights[id, default: [:]][bucket] = max(heights[id]?[bucket] ?? 0, p.height + p.radius)
            }
        }
        for i in particles.indices {
            if particles[i].support != nil { continue }
            let oldY = particles[i].y
            particles[i].x += wind * 90 * dt
            if particles[i].released { particles[i].fallSpeed = min(420, particles[i].fallSpeed + 250 * dt) }
            particles[i].y -= particles[i].fallSpeed * dt
            let x = particles[i].x
            let candidates = surfaces.filter {
                (!particles[i].released || $0.isDock) && x >= $0.frame.minX && x <= $0.frame.maxX && isExposed($0, x: x)
            }.sorted { $0.frame.maxY > $1.frame.maxY }
            for surface in candidates {
                let offset = x - surface.frame.minX
                let bucket = Int(offset / 6)
                let pile = min(18, heights[surface.id]?[bucket] ?? 0)
                let landing = surface.frame.maxY + pile + particles[i].radius
                if oldY >= landing && particles[i].y <= landing {
                    particles[i].support = surface.id
                    particles[i].offset = offset
                    particles[i].height = pile + particles[i].radius
                    particles[i].y = landing
                    particles[i].released = false
                    heights[surface.id, default: [:]][bucket] = min(18, pile + particles[i].radius * 0.7)
                    break
                }
            }
        }
        particles.removeAll { particle in
            if particle.y < bounds.minY - 30 || particle.x < bounds.minX - 100 || particle.x > bounds.maxX + 100 { return true }
            guard let cursor, let previousCursor else { return false }
            // Sweep a brush along the pointer's path. A stationary pointer doesn't erase snowfall.
            let dx = cursor.x - previousCursor.x, dy = cursor.y - previousCursor.y
            let lengthSquared = dx * dx + dy * dy
            guard lengthSquared > 0.5 else { return false }
            let t = max(0, min(1, ((particle.x - previousCursor.x) * dx + (particle.y - previousCursor.y) * dy) / lengthSquared))
            let px = particle.x - (previousCursor.x + t * dx)
            let py = particle.y - (previousCursor.y + t * dy)
            return px * px + py * py < 24 * 24
        }
        if particles.count > 6000 { particles.removeFirst(particles.count - 6000) }
    }
}
