import MaynardUI
import SwiftUI

/// One player's final line: avatar, first name, to-par and the gross total (RC-CT-02).
struct PlayerResultRow: View {
    let row: RoundCompleteContent.Row
    let photo: UIImage?

    var body: some View {
        HStack(spacing: DSSpacing.m) {
            PlayerAvatar(name: row.firstName, color: row.color.palette, photo: photo, size: .l)
            Text(verbatim: row.firstName).dsFont(.bodyEmphasized).foregroundStyle(Color.ds.textPrimary)
            Spacer(minLength: DSSpacing.s)
            ToParText(value: row.toPar, style: .bodyEmphasized)
            VStack(alignment: .trailing, spacing: DSSpacing.xxs) {
                Text(verbatim: "\(row.gross)").dsFont(.title).dsNumeric().foregroundStyle(Color.ds.textPrimary)
                if let net = row.net {
                    Text("Net \(net)", comment: "Player result: the total after frozen handicap strokes.")
                        .dsFont(.caption).foregroundStyle(Color.ds.textSecondary)
                        .accessibilityIdentifier("roundComplete.net.\(row.playerID)")
                }
            }
        }
        .frame(minHeight: 72)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("roundComplete.player.\(row.playerID)")
    }
}
