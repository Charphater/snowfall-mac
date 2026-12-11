import Foundation
import CoreGraphics

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
}
let bounds = CGRect(x: 0, y: 0, width: 1000, height: 900)
let window = SnowSurface(id: 1, frame: CGRect(x: 100, y: 200, width: 400, height: 300))
let dock = SnowSurface(id: -1, frame: CGRect(x: 0, y: 49, width: 1000, height: 1), isDock: true)
let model = SnowPhysics(bounds: bounds)
model.updateSurfaces([window, dock], now: 0)
model.particles = [SnowParticle(x: 200, y: 510, fallSpeed: 100)]
model.step(dt: 0.1, wind: 0, cursor: nil, previousCursor: nil)
check(model.particles[0].support == 1, "Snow must settle on the window")
check(model.particles[0].x == 200, "No wind must preserve horizontal position")
let settledY = model.particles[0].y
model.step(dt: 1, wind: 1, cursor: nil, previousCursor: nil)
check(model.particles[0].y == settledY, "Settled snow must stay put")
var moved = window
for (time, dx) in [(0.1, 25.0), (0.2, -25.0), (0.3, 25.0)] {
    moved.frame.origin.x = window.frame.origin.x + dx
    model.updateSurfaces([moved, dock], now: time)
}
check(model.particles[0].support == nil && model.particles[0].released, "Shaking must release the snow")
for _ in 0..<120 { model.step(dt: 1.0 / 30.0, wind: 0, cursor: nil, previousCursor: nil) }
check(model.particles[0].support == -1, "Released snow must fall to the Dock")
let p = model.particles[0]
model.step(dt: 0, wind: 0, cursor: CGPoint(x: p.x + 30, y: p.y), previousCursor: CGPoint(x: p.x - 30, y: p.y))
check(model.particles.isEmpty, "Cursor sweep must brush snow away")
model.particles = [SnowParticle(x: 200, y: 502, support: 1, offset: 100, height: 2)]
model.updateSurfaces([dock], now: 1)
check(model.particles[0].support == nil, "Closing a window must release its snow")
let occluder = SnowSurface(id: 2, frame: CGRect(x: 150, y: 300, width: 100, height: 300))
model.updateSurfaces([occluder, window, dock], now: 2)
check(!model.isExposed(window, x: 200), "Rear window ledges must respect occlusion")
check(model.isExposed(window, x: 300), "Uncovered ledges must collect snow")
var slow = ShakeTracker()
check(!slow.moved(dx: 30, now: 0), "A normal drag must not shake snow loose")
check(!slow.moved(dx: -30, now: 2), "Slow reversals must not count as a shake")
check(!slow.moved(dx: 30, now: 4), "Slow reversals must not count as a shake")
print("PASS: settling, no wind, stationary piles, shake, Dock landing, brushing, closed windows, occlusion, slow dragging")

let dense = SnowPhysics(bounds: bounds)
dense.updateSurfaces([window, dock], now: 0)
for offset in stride(from: 60, through: 180, by: 6) {
    for _ in 0..<8 {
        dense.particles.append(SnowParticle(x: 100 + CGFloat(offset), y: 502, support: 1, offset: CGFloat(offset), height: 2))
    }
}
let profile = dense.driftProfiles()[1]!
check(profile[30...50].allSatisfy { $0 > 15 }, "Neighboring deposits must merge into a dense bank without gaps")
check(profile.allSatisfy { $0 <= 28 }, "Snowbanks must stay bounded")
check(profile[0] == 0, "Empty ledges must not receive invented snow")
dense.step(dt: 0, wind: 0, cursor: CGPoint(x: 220, y: 510), previousCursor: CGPoint(x: 200, y: 510))
check(dense.driftProfiles()[1]![35] < profile[35], "Brushing must remove the dense snowbank too")
print("PASS: dense continuous banks, bounded height, empty ledges, brushable accumulation")
