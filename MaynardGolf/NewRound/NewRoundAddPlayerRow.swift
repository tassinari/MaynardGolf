import MaynardUI
import SwiftUI

/// Opens the picker for the exact empty slot or match side (NR-PLY-06).
struct NewRoundAddPlayerRow: View {
    let destination: PlayerSlots.Destination
    let pick: (PlayerSlots.Destination) -> Void

    var body: some View {
        Button { pick(destination) } label: {
            HStack(spacing: DSSpacing.m) {
                Image(systemName: "plus").frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4])))
                Text("Add player").dsFont(.bodyEmphasized)
                Spacer()
            }
            .foregroundStyle(Color.ds.primaryAction)
            .padding(.vertical, DSSpacing.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
