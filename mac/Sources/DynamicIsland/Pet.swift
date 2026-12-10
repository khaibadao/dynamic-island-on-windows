import AppKit
import SwiftUI

/// Mây strolling from one end of the pill to the other.
struct WalkState: Equatable {
    let start: Date
    let toLeft: Bool
    /// Pictures: a fixed point along the way (0…1).
    var at: Double? = nil
    static let seconds: Double = 2.6
}

/// How the pointer has been moving near the notch (for following, drowsy and dizzy).
struct EyeWatch {
    var zoneSince: Date?
    var leftZoneAt: Date?
    var lastMove = Date()
    var lastDizzy = Date.distantPast
    var last = CGPoint.zero
    var lastDir = CGPoint.zero
    var lastSign = 0
    var reversals: [Date] = []
}

/// Port of the Windows NotchWindow parts that bring the notch to life: the eyes (every 30 s a
/// face that suits the moment, following the pointer, dizzy when it's shaken), Mây's strolls
/// every 10–15 s, and reactions (love when a tree grows, sad when it dies, surprise when the
/// timer ends, angry at a distraction).
extension IslandModel {
    static var idleSeconds: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    var pillBusy: Bool { music.track != nil || focus.running || focus.onBreak || quickTimer != nil }
    var canShowEyes: Bool { !expanded && pop == nil && !inCall }

    /// Mây's growth: every tree grown is a meal (Windows: 1 + min(0.3, trees × 0.015)).
    var catGrowth: CGFloat { 1 + min(0.3, CGFloat(focus.totalTrees) * 0.015) }
    var catTooltip: String {
        "\(catMood.caption) · đã được ăn \(focus.totalTrees) phần (mỗi cây trồng xong là 1 phần)"
    }

    func startPet() {
        eyesTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.eyesTick() }
        scheduleWalk()
    }

    /// Plays an expression now (e.g. "surprise" when the timer rings). False if it can't show.
    @discardableResult
    func react(_ kind: String, idle: Bool = false) -> Bool {
        guard canShowEyes else { return false }
        endWalk()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { eyes.play(kind, interruptible: idle) }
        return true
    }

    /// Every 30 s: sleepy when you've stopped for 3 minutes, now and then happy with music, else a random face.
    func eyesTick() {
        guard canShowEyes, !eyes.visible else { return }
        let kind: String
        if Self.idleSeconds >= 180 { kind = "sleepy" }
        else if music.track?.playing == true && Int.random(in: 0..<3) == 0 { kind = "happy" }
        else { kind = randomFace() }
        if walk != nil { eyesPending = kind; return }
        react(kind, idle: true)
    }

    private func randomFace() -> String {
        var face: String
        repeat { face = EyeBook.idle.randomElement()! } while face == lastFace
        lastFace = face
        return face
    }

    // ── Mây's strolls ──
    func scheduleWalk() {
        walkTimer?.invalidate()
        walkTimer = Timer.scheduledTimer(withTimeInterval: 10 + Double.random(in: 0..<5), repeats: false) { [weak self] _ in
            self?.startWalk()
            self?.scheduleWalk()
        }
    }

    func startWalk() {
        let s = Store.shared.s
        guard s.showCat, s.mayWalks, !inCall, walk == nil, !eyes.visible, !expanded, pop == nil, alert == nil,
              !focus.running, pillBusy, Self.idleSeconds < 600 else { return }
        let w = WalkState(start: Date(), toLeft: !catOnLeft)
        walk = w
        DispatchQueue.main.asyncAfter(deadline: .now() + WalkState.seconds) { [weak self] in
            guard let self, self.walk == w else { return }
            self.catOnLeft = w.toLeft
            self.endWalk()
        }
    }

    func endWalk() {
        guard walk != nil else { return }
        walk = nil
        if let k = eyesPending {
            eyesPending = nil
            DispatchQueue.main.async { self.react(k, idle: true) }
        }
    }

    // ── Eyes watching the pointer ──
    /// `p`: the pointer, in points from the notch's centre (x right, y down from the screen's top).
    func watchEyes(_ p: CGPoint, screenHeight: CGFloat) {
        let now = Date()
        let w = collapsedWidth, h = notchSize.height
        let zoneHeight = 100 + screenHeight * 0.2
        let inZone = abs(p.x) <= 240 && p.y >= -10 && p.y <= zoneHeight

        guard inZone, canShowEyes else {
            eyeWatch.zoneSince = nil
            eyeWatch.reversals.removeAll()
            if eyes.following {
                // Keep looking where the pointer went for a moment, then back to rest
                if eyeWatch.leftZoneAt == nil { eyeWatch.leftZoneAt = now }
                if now.timeIntervalSince(eyeWatch.leftZoneAt!) >= 1 {
                    withAnimation(.easeOut(duration: 0.25)) { eyes.following = false }
                    eyeWatch.leftZoneAt = nil
                }
            }
            return
        }
        eyeWatch.leftZoneAt = nil
        if eyeWatch.zoneSince == nil { eyeWatch.zoneSince = now }

        // Still for a while → drowsy; shaken back and forth → dizzy
        let dx = p.x - eyeWatch.last.x, dy = p.y - eyeWatch.last.y
        if abs(dx) > 1 || abs(dy) > 1 { eyeWatch.lastMove = now }
        if abs(dx) > 12 {
            let sign = dx > 0 ? 1 : -1
            if eyeWatch.lastSign != 0 && sign != eyeWatch.lastSign { eyeWatch.reversals.append(now) }
            eyeWatch.lastSign = sign
        }
        eyeWatch.last = p
        eyeWatch.reversals.removeAll { now.timeIntervalSince($0) > 1.2 }
        if eyeWatch.reversals.count >= 4 && now.timeIntervalSince(eyeWatch.lastDizzy) > 8 {
            eyeWatch.lastDizzy = now
            eyeWatch.reversals.removeAll()
            eyes.following = false
            react("dizzy")
            return
        }

        // Only once the pointer stays around for 0.3 s (not when it just passes by)
        guard now.timeIntervalSince(eyeWatch.zoneSince!) >= 0.3 else { return }
        let dir = CGPoint(x: max(-1, min(1, p.x / (w / 2 + 80))), y: max(-1, min(1, (p.y - h / 2) / 60)))
        eyeWatch.lastDir = dir
        // An idle face gives way to following; a reaction finishes first
        if eyes.expression != nil && !eyes.interruptible { return }
        if eyes.expression != nil { eyes.expression = nil }
        if !eyes.following {
            endWalk()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { eyes.following = true }
        }
        let drowsy = now.timeIntervalSince(eyeWatch.lastMove) > 4
        let squint = abs(p.x) <= w / 2 && p.y <= h
        if eyes.drowsy != drowsy { eyes.drowsy = drowsy }
        if eyes.squint != squint { eyes.squint = squint }
        if abs(eyes.look.x - dir.x) > 0.01 || abs(eyes.look.y - dir.y) > 0.01 { eyes.look = dir }
    }

    /// Two-finger sideways swipe on the open panel: previous / next tab, one per gesture.
    func stepTab(_ by: Int) {
        let all = IslandTab.allCases
        guard let i = all.firstIndex(of: tab) else { return }
        let j = (i + by + all.count) % all.count
        withAnimation(.easeInOut(duration: 0.2)) { tab = all[j] }
    }
}
