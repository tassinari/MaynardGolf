import SwiftUI

/// Uses each row's actual laid-out height for upper/lower-half insertion (NR-PLY-03, NR-TM-01).
/// Card and empty-row targets omit a player ID and append; all side limits remain in PlayerSlots.
struct NewRoundDropTarget: ViewModifier {
    let model: NewRoundViewModel
    var target: UUID?
    var side: Int?
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .dropDestination(for: String.self) { items, session in
                guard let payload = items.first else { return }
                withAnimation {
                    _ = model.drop(payload, on: target, after: session.location.y > height / 2, side: side)
                }
            }
    }
}
