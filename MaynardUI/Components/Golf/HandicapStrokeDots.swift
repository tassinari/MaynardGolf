import SwiftUI

/// One dot per received stroke, shared by score-board names and entry headers (DS-GF-09, HP-ES-HC-01; #384).
/// Callers supply frozen per-hole allocations and own the surrounding score's spoken label.
public struct HandicapStrokeDots: View {
    private let count: Int
    @ScaledMetric(relativeTo: .caption) private var diameter: CGFloat = 5

    public init(count: Int) { self.count = max(0, count) }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { _ in
                Circle().frame(width: diameter, height: diameter)
            }
        }
        .foregroundStyle(Color.ds.onImagery)
    }
}

#Preview("Received strokes") {
    VStack(spacing: DSSpacing.m) {
        ForEach([0, 1, 2, 6], id: \.self) { HandicapStrokeDots(count: $0) }
    }.padding().background(Color.ds.primaryAction)
}
#Preview("Received strokes / Dark") {
    HandicapStrokeDots(count: 2).padding().background(Color.ds.primaryAction).preferredColorScheme(.dark)
}
