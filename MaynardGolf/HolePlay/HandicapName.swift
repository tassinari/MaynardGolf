import MaynardUI
import SwiftUI

/// A score-board name with its frozen received strokes immediately to the right (HP-LB-05, HP-PS-03, HP-ES-HC-01).
/// The label stays flexible while the dots keep their natural width, including when a long name truncates.
struct HandicapName<Content: View>: View {
    let strokes: Int
    var nameIdentifier = ""
    var dotsIdentifier = ""
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: DSSpacing.xxs) {
            content.accessibilityIdentifier(nameIdentifier)
            if strokes > 0 {
                HandicapStrokeDots(count: strokes)
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: ScoreEntryHandicap.dotLabel(for: strokes)))
                    .accessibilityIdentifier(dotsIdentifier)
            }
        }
    }
}

#Preview("Name with received strokes") {
    VStack(alignment: .leading) {
        ForEach([0, 1, 2, -1], id: \.self) { strokes in
            HandicapName(strokes: strokes) {
                Text(verbatim: "Mark").dsFont(.bodyEmphasized).foregroundStyle(Color.ds.onImagery)
            }
        }
    }.padding().background(Color.ds.imageryBackdrop)
}
#Preview("Long name / Dark") {
    HandicapName(strokes: 2) {
        Text(verbatim: "Alexanderthegreat").dsFont(.bodyEmphasized).lineLimit(1)
    }.frame(width: 120).padding().background(Color.ds.imageryBackdrop).preferredColorScheme(.dark)
}
