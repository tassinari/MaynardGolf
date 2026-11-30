import MaynardUI
import SwiftUI

/// Every surviving side member in card order, including a solo scramble side (HP-ES-TM-01, #335).
struct TeamEntryAvatars: View {
    let model: HolePlayViewModel
    let members: [PlayerSnapshot]

    var body: some View {
        HStack(spacing: -DSSpacing.m) {
            ForEach(members) { member in
                PlayerAvatar(name: member.firstName, color: member.color.palette,
                             photo: model.avatar(member), size: .s)
                    .overlay(Circle().strokeBorder(Color.ds.onImagery.opacity(0.5), lineWidth: 1))
            }
        }
        .accessibilityHidden(true)
    }
}
