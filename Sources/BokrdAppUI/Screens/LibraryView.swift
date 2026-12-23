#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct LibraryView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedType: MediaType = .manga
    @State private var selectedCategoryId: String?
    @State private var searchText = ""
    @State private var showSearch = false

    private let columns = [
        GridItem(.adaptive(minimum: 110), spacing: 12)
    ]

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackdrop()
                VStack(spacing: 16) {
                    // Tadami "Titles" header with circular glass buttons
                    HStack {
                        Text("Titles")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Button { showSearch.toggle() } label: {
                            Image(systemName: "magnifyingglass").auroraCircleIconButton()
                        }
                        Menu {
                            Toggle("Downloaded Only", isOn: $container.downloadedOnly)
                        } label: {
                            Image(systemName: "line.3.horizontal.decrease").auroraCircleIconButton()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    if showSearch {
                        TextField("Filter titles...", text: $searchText)
                            .padding(12)
                            .auroraGlassCard(cornerRadius: 14)
                            .padding(.horizontal, 16)
                    }

                    AuroraPillSwitcher(
                        options: [(.manga, "Manga"), (.novel, "Novel")],
                        selection: $selectedType
                    )
                    .padding(.horizontal, 16)

                    if !container.categories.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                categoryChip("All", id: nil)
                                ForEach(container.categories) { cat in
                                    categoryChip(cat.name, id: cat.id)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    if filteredItems.isEmpty {
                        Spacer()
                        VStack(spacing: 12) {
                            Text("Σ(ಠ_ಠ)")
                                .font(.system(size: 46, weight: .regular))
                                .foregroundStyle(.white.opacity(0.85))
                            Text("Category is empty")
                                .font(.headline)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 16) {
                                ForEach(filteredItems) { item in
                                    NavigationLink(destination: TitleCardView(item: item)) {
                                        MediaCoverCard(item: item, badgeText: item.mediaType == .novel ? "NOVEL" : nil)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 100)
                        }
                    }
                }
            }
            #if os(iOS)
            .navigationBarHidden(true)
            #endif
        }
    }

    private func categoryChip(_ label: String, id: String?) -> some View {
        let isSelected = selectedCategoryId == id
        return Button {
            selectedCategoryId = id
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(isSelected ? AuroraTheme.accent.opacity(0.30) : AuroraTheme.surface)
                        .overlay(Capsule().stroke(isSelected ? AuroraTheme.accent : AuroraTheme.glassBorder, lineWidth: 1))
                )
                .foregroundStyle(isSelected ? .white : AuroraTheme.textSecondary)
        }
    }

    private var filteredItems: [MediaItem] {
        container.libraryItems.filter { item in
            let matchesType = item.mediaType == selectedType
            let matchesCat = selectedCategoryId == nil || item.categoryId == selectedCategoryId
            let matchesQuery = searchText.isEmpty || item.title.localizedCaseInsensitiveContains(searchText)
            let matchesDownload = !container.downloadedOnly || item.favorite
            return matchesType && matchesCat && matchesQuery && matchesDownload
        }
    }
}
#endif
