#if canImport(SwiftUI)
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import BokrdDomain
import BokrdExtensionAPI

/// Full-bleed edge-to-edge hero Title Card matching Tadami Aurora screenshot 5.jpg.
public struct TitleCardView: View {
    @EnvironmentObject private var container: AppContainer
    public let item: MediaItem
    @State private var currentItem: MediaItem
    @State private var chapters: [Chapter] = []
    @State private var isLoadingChapters: Bool = false
    @State private var chapterError: String?
    @State private var copiedTrace: Bool = false
    @State private var sortAscending: Bool = true

    private var ascendingChapters: [Chapter] {
        chapters.sorted { a, b in
            if a.chapterNumber >= 0 && b.chapterNumber >= 0 && a.chapterNumber != b.chapterNumber {
                return a.chapterNumber < b.chapterNumber
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    private var sortedChapters: [Chapter] {
        sortAscending ? ascendingChapters : ascendingChapters.reversed()
    }

    private var resumeTargetChapter: (chapter: Chapter, label: String)? {
        let ordered = ascendingChapters
        guard let first = ordered.first else { return nil }
        if let latestHistory = container.history
            .filter({ $0.mediaItemId == currentItem.id })
            .max(by: { $0.readAt < $1.readAt }),
           let matched = ordered.first(where: { $0.id == latestHistory.chapterId })
        {
            if matched.chapterNumber >= 0 {
                let numStr = matched.chapterNumber.truncatingRemainder(dividingBy: 1) == 0
                    ? String(Int(matched.chapterNumber))
                    : String(format: "%.1f", matched.chapterNumber)
                return (matched, "Resume · Ch. \(numStr)")
            }
            return (matched, "Resume")
        }
        if let lastReadIdx = ordered.lastIndex(where: { $0.read }) {
            let target = (lastReadIdx + 1 < ordered.count) ? ordered[lastReadIdx + 1] : ordered[lastReadIdx]
            if target.chapterNumber >= 0 {
                let numStr = target.chapterNumber.truncatingRemainder(dividingBy: 1) == 0
                    ? String(Int(target.chapterNumber))
                    : String(format: "%.1f", target.chapterNumber)
                return (target, "Resume · Ch. \(numStr)")
            }
            return (target, "Resume")
        }
        return (first, "Start")
    }

    private var isNovelApkSource: Bool {
        guard let src = container.loadedNovelSources.first(where: { $0.id == currentItem.sourceId }),
              let ext = container.installedExtensions.first(where: { $0.packageName == src.pluginId })
        else { return false }
        return ext.localPath.lowercased().hasSuffix(".apk")
    }

    public init(item: MediaItem) {
        self.item = item
        self._currentItem = State(initialValue: item)
    }

    public var body: some View {
        ZStack {
            AuroraBackdrop()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    // Edge-to-edge hero artwork with bottom scrim
                    ZStack(alignment: .bottomLeading) {
                        Group {
                            if let thumb = currentItem.thumbnailUrl, let url = URL(string: thumb) {
                                AsyncImage(url: url) { phase in
                                    if let image = phase.image {
                                        image.resizable().scaledToFill()
                                    } else {
                                        AuroraTheme.heroGradient
                                    }
                                }
                            } else {
                                AuroraTheme.heroGradient
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 410)
                        .clipped()

                        LinearGradient(
                            colors: [.clear, AuroraTheme.backgroundDeep.opacity(0.65), AuroraTheme.backgroundDeep],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            Text(currentItem.title)
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            HStack(spacing: 10) {
                                Label("N/A", systemImage: "star.fill")
                                    .foregroundStyle(.yellow)
                                Text("•")
                                Text(currentItem.status.displayName)
                                Text("•")
                                Text("\(chapters.count) chapters")
                            }
                            .font(.subheadline)
                            .foregroundStyle(AuroraTheme.textSecondary)
                            if let thumb = currentItem.thumbnailUrl, !thumb.isEmpty {
                                Text("cover: \(thumb)")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(AuroraTheme.textSecondary.opacity(0.65))
                                    .lineLimit(1)
                            } else {
                                Text("cover: (empty)")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(AuroraTheme.textSecondary.opacity(0.65))
                            }
                            Text("url: \(currentItem.url)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(AuroraTheme.textSecondary.opacity(0.55))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 18)
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        // Wide glossy sky-blue primary action pill (Start / Resume)
                        if let target = resumeTargetChapter {
                            NavigationLink {
                                if currentItem.mediaType == .novel || isNovelApkSource {
                                    NovelReaderView(item: currentItem, chapter: target.chapter, allChapters: ascendingChapters)
                                } else {
                                    MangaReaderView(item: currentItem, chapter: target.chapter)
                                }
                            } label: {
                                Label(target.label, systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 15)
                                    .background(AuroraTheme.pillGradient)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .shadow(color: AuroraTheme.accent.opacity(0.45), radius: 12, y: 4)
                            }
                        }

                        // Secondary glass actions row
                        HStack(spacing: 10) {
                            Button {
                                container.toggleFavorite(item: currentItem)
                                currentItem.favorite.toggle()
                            } label: {
                                Label(currentItem.favorite ? "In Library" : "Add", systemImage: currentItem.favorite ? "heart.fill" : "heart")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .auroraGlassCard(cornerRadius: 14)
                                    .foregroundStyle(currentItem.favorite ? AuroraTheme.accentSecondary : .white)
                            }
                            Button {
                                container.addTreasuryNote(
                                    kind: .bookmark,
                                    title: currentItem.title,
                                    body: currentItem.description ?? "Saved from Title Card",
                                    sourceTitle: currentItem.mediaType.rawValue.capitalized
                                )
                                container.activeStatusMessage = "Saved to Treasury."
                            } label: {
                                Label("Treasury", systemImage: "archivebox.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .auroraGlassCard(cornerRadius: 14)
                                    .foregroundStyle(.white)
                            }
                            if let url = URL(string: currentItem.url), url.scheme?.hasPrefix("http") == true {
                                Button {
                                    container.cloudflareChallenge = CloudflareChallengeRequest(url: url, sourceId: currentItem.sourceId)
                                } label: {
                                    Image(systemName: "globe")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(11)
                                        .auroraGlassCard(cornerRadius: 14)
                                        .foregroundStyle(.white)
                                }
                            }
                        }

                        if let desc = currentItem.description, !desc.isEmpty {
                            Text(desc)
                                .font(.subheadline)
                                .foregroundStyle(AuroraTheme.textSecondary)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 14) {
                                Text("Chapters (\(chapters.count))")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Spacer()
                                Button {
                                    sortAscending.toggle()
                                } label: {
                                    Image(systemName: sortAscending ? "arrow.up" : "arrow.down")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(AuroraTheme.accentSecondary)
                                }
                                Button {
                                    Task { await fetchRemoteDetailsAndChapters() }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(AuroraTheme.accentSecondary)
                                }
                                .disabled(isLoadingChapters)
                            }
                            if isLoadingChapters && chapters.isEmpty {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text("Loading chapters...")
                                        .font(.footnote)
                                        .foregroundStyle(AuroraTheme.textSecondary)
                                }
                                .padding(.vertical, 8)
                            } else if let chapterError, chapters.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Could not load chapters")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.orange)
                                    ScrollView {
                                        Text(chapterError)
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(AuroraTheme.textSecondary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .frame(maxHeight: 160)
                                    Button(copiedTrace ? "Copied" : "Copy Trace") {
                                        #if canImport(UIKit)
                                        UIPasteboard.general.string = "\(currentItem.title): \(chapterError)"
                                        #endif
                                        copiedTrace = true
                                    }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .auroraGlassCard(cornerRadius: 12)
                                    .foregroundStyle(.white)
                                }
                                .padding(12)
                                .auroraGlassCard(cornerRadius: 14)
                            } else if chapters.isEmpty {
                                Text("No chapters loaded yet.")
                                    .font(.footnote)
                                    .foregroundStyle(AuroraTheme.textSecondary)
                            } else {
                                ForEach(sortedChapters) { ch in
                                    HStack {
                                        NavigationLink {
                                            if currentItem.mediaType == .novel || isNovelApkSource {
                                                NovelReaderView(item: currentItem, chapter: ch, allChapters: sortedChapters)
                                            } else {
                                                MangaReaderView(item: currentItem, chapter: ch)
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(ch.name)
                                                    .foregroundStyle(ch.read ? AuroraTheme.textSecondary : .white)
                                                if let scan = ch.scanlator, !scan.isEmpty {
                                                    Text(scan).font(.caption).foregroundStyle(AuroraTheme.textSecondary)
                                                }
                                            }
                                        }
                                        Spacer()
                                        Button {
                                            container.queueDownload(item: currentItem, chapter: ch)
                                        } label: {
                                            Image(systemName: ch.downloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                                                .foregroundStyle(AuroraTheme.accentSecondary)
                                        }
                                    }
                                    .padding(14)
                                    .auroraGlassCard(cornerRadius: 14)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 100)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            if let refreshed = try? container.libraryRepository.fetchMediaItem(id: item.id) {
                currentItem = refreshed
            }
            let dbChapters = (try? container.libraryRepository.fetchChapters(mediaItemId: item.id)) ?? []
            if dbChapters.count >= chapters.count {
                chapters = dbChapters
            }
        }
        .task {
            if chapters.count <= 1 {
                await fetchRemoteDetailsAndChapters()
            }
        }
    }

    private func fetchRemoteDetailsAndChapters() async {
        isLoadingChapters = true
        chapterError = nil
        copiedTrace = false
        defer { isLoadingChapters = false }

        do {
            let resolvedId = try await container.ensureSourceLoaded(sourceId: currentItem.sourceId, mediaType: currentItem.mediaType)
            let isNovelApk: Bool = {
                guard currentItem.mediaType == .novel,
                      let src = container.loadedNovelSources.first(where: { $0.id == currentItem.sourceId }),
                      let ext = container.installedExtensions.first(where: { $0.packageName == src.pluginId })
                else { return false }
                return ext.localPath.lowercased().hasSuffix(".apk")
            }()

            if currentItem.mediaType == .manga || isNovelApk {
                if var updated = try? await container.activeMangaRuntime.details(sourceId: resolvedId, item: currentItem) {
                    updated.id = currentItem.id
                    updated.sourceId = currentItem.sourceId
                    updated.mediaType = currentItem.mediaType
                    currentItem = updated
                }
                let fetched = try await container.activeMangaRuntime.chapters(sourceId: resolvedId, item: currentItem)
                chapters = fetched
            } else {
                if let updated = try? await container.novelRuntime.details(sourceId: resolvedId, item: currentItem) {
                    currentItem = updated
                }
                let fetched = try await container.novelRuntime.chapters(sourceId: resolvedId, item: currentItem)
                chapters = fetched
            }
            if !chapters.isEmpty {
                try? container.libraryRepository.upsertMediaItem(currentItem)
                try? container.libraryRepository.upsertChapters(chapters)
            }
        } catch let extErr as ExtensionError {
            if case .cloudflareRequired = extErr {
                container.handleError(extErr)
            } else {
                chapterError = extErr.localizedDescription
                container.logDiagnostic("Chapters [\(currentItem.title)]: \(extErr.localizedDescription)")
            }
        } catch {
            chapterError = error.localizedDescription
            container.logDiagnostic("Chapters [\(currentItem.title)]: \(error.localizedDescription)")
        }
    }
}
#endif
