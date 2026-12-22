#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct MediaCoverCard: View {
    public let item: MediaItem
    public var badgeText: String?

    public init(item: MediaItem, badgeText: String? = nil) {
        self.item = item
        self.badgeText = badgeText
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: AuroraTheme.coverRadius)
                    .fill(AuroraTheme.surfaceElevated)
                    .overlay {
                        if let thumb = item.thumbnailUrl, let url = URL(string: thumb) {
                            AsyncImage(url: url) { phase in
                                if let image = phase.image {
                                    image.resizable().scaledToFill()
                                } else {
                                    Image(systemName: item.mediaType == .manga ? "book.pages" : "text.book.closed")
                                        .font(.title2)
                                        .foregroundStyle(AuroraTheme.textSecondary)
                                }
                            }
                        } else {
                            Image(systemName: item.mediaType == .manga ? "book.pages" : "text.book.closed")
                                .font(.title2)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: AuroraTheme.coverRadius))
                    .aspectRatio(2 / 3, contentMode: .fit)

                if let badgeText {
                    Text(badgeText)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(AuroraTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                        .padding(6)
                }
            }

            Text(item.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AuroraTheme.textPrimary)
                .lineLimit(2)
        }
    }
}
#endif
