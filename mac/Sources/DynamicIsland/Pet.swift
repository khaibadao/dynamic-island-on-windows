import AppKit
import SwiftUI

/// Mây in the open panel (she grows with every tree), and the sideways swipe between tabs.
extension IslandModel {
    /// Mây's growth: every tree grown is a meal (Windows: 1 + min(0.3, trees × 0.015)).
    var catGrowth: CGFloat { 1 + min(0.3, CGFloat(focus.totalTrees) * 0.015) }
    var catTooltip: String {
        "\(catMood.caption) · đã được ăn \(focus.totalTrees) phần (mỗi cây trồng xong là 1 phần)"
    }

    /// Two-finger sideways swipe on the open panel: previous / next tab, one per gesture.
    func stepTab(_ by: Int) {
        let all = IslandTab.allCases
        guard let i = all.firstIndex(of: tab) else { return }
        let j = (i + by + all.count) % all.count
        withAnimation(.easeInOut(duration: 0.2)) { tab = all[j] }
    }
}
