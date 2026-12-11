import AppKit

/// Snow is drawn as branching crystals in the air and a solid snowbank on a ledge.
enum SnowRenderer {
    static func draw(physics: SnowPhysics, origin: CGPoint, time: TimeInterval) {
        let profiles = physics.driftProfiles()
        for surface in physics.surfaces {
            guard let heights = profiles[surface.id] else { continue }
            let bank = NSBezierPath()
            var drawing = false
            var lastX: CGFloat = 0
            let baseline = surface.frame.maxY - origin.y
            for index in 0...heights.count {
                let offset = min(surface.frame.width, CGFloat(index) * SnowPhysics.driftSpacing)
                let x = surface.frame.minX + offset - origin.x
                let height = index < heights.count && physics.isExposed(surface, x: x + origin.x) ? heights[index] : 0
                if height > 0.05 {
                    if !drawing { bank.move(to: CGPoint(x: x, y: baseline)); drawing = true }
                    bank.line(to: CGPoint(x: x, y: baseline + height))
                    lastX = x
                } else if drawing {
                    bank.line(to: CGPoint(x: lastX + SnowPhysics.driftSpacing, y: baseline))
                    bank.close()
                    drawing = false
                }
            }
            NSColor(calibratedRed: 0.94, green: 0.97, blue: 1, alpha: 1).setFill()
            bank.fill()
        }
        let crystals = NSBezierPath()
        crystals.lineWidth = 0.8
        crystals.lineCapStyle = .round
        crystals.lineJoinStyle = .round
        for particle in physics.particles where particle.support == nil {
            let center = CGPoint(x: particle.x - origin.x, y: particle.y - origin.y)
            let radius = particle.radius * 1.6
            let rotation = Double(particle.fallSpeed) + time * 0.25
            for arm in 0..<6 {
                let angle = rotation + Double(arm) * .pi / 3
                let dx = CGFloat(cos(angle)), dy = CGFloat(sin(angle))
                let tip = CGPoint(x: center.x + dx * radius, y: center.y + dy * radius)
                crystals.move(to: center)
                crystals.line(to: tip)
                if radius >= 3 {
                    let joint = CGPoint(x: center.x + dx * radius * 0.55, y: center.y + dy * radius * 0.55)
                    for side: CGFloat in [-1, 1] {
                        crystals.move(to: joint)
                        crystals.line(to: CGPoint(x: joint.x + (dx * 0.25 - dy * side * 0.22) * radius,
                                                  y: joint.y + (dy * 0.25 + dx * side * 0.22) * radius))
                    }
                }
            }
        }
        NSColor.white.withAlphaComponent(0.9).setStroke()
        crystals.stroke()
    }
}
