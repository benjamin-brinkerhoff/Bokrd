#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct LibraryView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var selectedType: MediaType?
    @State private var searchText = ""

    private let columns = [
        GridItem(.adaptive(minimum: 110), spacing: 12)
    ]

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Media Type", selection: $selectedType) {
                    Text("All").tag(MediaType?.none)
                    Text("Manga").tag(MediaType?.some(.manga))
                    Text("Novels").tag(MediaType?.some(.novel))
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if filteredItems.isEmpty {
                    ContentUnavailableView(
                        "Your Library Is Empty",
                        systemImage: "books.vertical",
                        description: Text("Browse sources and add manga or novels to your library.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(filteredItems) { item in
                                NavigationLink(destination: TitleCardView(item: item)) {
                                    MediaCoverCard(item: item, badgeText: item.mediaType == .novel ? "NOVEL" : nil)
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            .background(AuroraTheme.background.ignoresSafeArea())
            .navigationTitle("Library")
            .searchable(text: $searchText, prompt: "Filter library")
        }
    }

    private var filteredItems: [MediaItem] {
        container.libraryItems.filter { item in
            let matchesType = selectedType == nil || item.mediaType == selectedType
            let matchesQuery = searchText.isEmpty || item.title.localizedCaseInsensitiveContains(searchText)
            return matchesType && matchesQuery
        }
    }
}
#endif
