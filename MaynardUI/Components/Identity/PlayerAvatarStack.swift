import SwiftUI
import UIKit

/// Ordered overlapping side avatars for match results and authoritative scramble chips (DS-ID-04, #340).
public struct PlayerAvatarStack: View {
    public struct Member: Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let color: PlayerPalette
        public let photo: UIImage?

        public init(id: UUID, name: String, color: PlayerPalette, photo: UIImage? = nil) {
            self.id = id
            self.name = name
            self.color = color
            self.photo = photo
        }
    }

    private let members: [Member]
    private let size: AvatarSize

    public init(members: [Member], size: AvatarSize = .m) {
        self.members = members
        self.size = size
    }

    public var body: some View {
        HStack(spacing: -size.rawValue * 0.35) {
            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                PlayerAvatar(name: member.name, color: member.color, photo: member.photo, size: size)
                    .zIndex(Double(members.count - index))
            }
        }
        .accessibilityHidden(true)
    }
}
