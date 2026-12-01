import MaynardUI
import SwiftUI

/// Shared team boundary and winning chip for the compact board and expanded Players panel (#364).
struct MatchTeamGroup<Content: View>: View {
    let tag: String?
    let side: Int
    let isShown: Bool
    var compact = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, compact ? 6 : 14)
            .padding(.top, compact ? 14 : 0)
            .padding(.bottom, compact ? 6 : 0)
            .frame(maxWidth: .infinity)
            .overlay {
                RoundedRectangle(cornerRadius: compact ? 18 : 22)
                    .strokeBorder(Color.ds.onImagery.opacity(0.5), lineWidth: 1.5)
            }
            .overlay(alignment: .top) {
                if let tag {
                    MatchTag(text: tag, side: side, isShown: isShown, highlighted: true)
                        .offset(y: -12)
                }
            }
            .accessibilityElement(children: .contain)
    }
}

#if DEBUG
#Preview("Leading team") {
    MatchTeamGroup(tag: "2 UP", side: 0, isShown: true) {
        Text(verbatim: "Mark & Scottie").foregroundStyle(Color.ds.onImagery).frame(height: 144)
    }.padding(24).background(Color.ds.imageryBackdrop)
}
#Preview("Other team / Dark") {
    MatchTeamGroup(tag: nil, side: 1, isShown: true, compact: true) {
        Text(verbatim: "Tiger & Phil").foregroundStyle(Color.ds.onImagery).frame(height: 58)
    }.padding(24).background(Color.ds.imageryBackdrop).preferredColorScheme(.dark)
}
#endif
