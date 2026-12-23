#if canImport(SwiftUI)
import SwiftUI
import UniformTypeIdentifiers

public struct DataStorageView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var backupText = ""
    @State private var showExportSheet = false
    @State private var showImportSheet = false
    @State private var showFileImporter = false

    public init() {}

    public var body: some View {
        let extBytes = container.extensionStorageBytes()
        let formattedSize = ByteCountFormatter.string(fromByteCount: extBytes, countStyle: .file)

        ZStack {
            AuroraBackdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Storage card
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Storage Overview")
                            .font(.headline)
                            .foregroundStyle(.white)
                        LabeledContent("Installed Extensions Size", value: formattedSize)
                            .foregroundStyle(AuroraTheme.textSecondary)
                        LabeledContent("Library Titles", value: "\(container.libraryItems.count)")
                            .foregroundStyle(AuroraTheme.textSecondary)
                        LabeledContent("History Entries", value: "\(container.history.count)")
                            .foregroundStyle(AuroraTheme.textSecondary)
                        Button {
                            container.clearImageCache()
                        } label: {
                            Label("Clear Image & Network Cache", systemImage: "trash")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .auroraGlassCard(cornerRadius: 14)
                                .foregroundStyle(.white)
                        }
                        .padding(.top, 6)
                    }
                    .padding(18)
                    .auroraGlassCard()

                    // Backup & Restore card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Backup & Restore")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("Import Tadami / Mihon / Aniyomi .tachibk (.proto.gz) backups directly from Android, or export/restore Bokrd JSON backups.")
                            .font(.caption)
                            .foregroundStyle(AuroraTheme.textSecondary)

                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Import Tadami / Mihon (.tachibk)", systemImage: "doc.badge.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(AuroraTheme.pillGradient)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        Button {
                            if let json = container.exportBackupJSON() {
                                backupText = json
                                showExportSheet = true
                            }
                        } label: {
                            Label("Create Backup JSON", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .auroraGlassCard(cornerRadius: 14)
                                .foregroundStyle(.white)
                        }

                        Button {
                            backupText = ""
                            showImportSheet = true
                        } label: {
                            Label("Paste Backup JSON", systemImage: "square.and.arrow.down")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .auroraGlassCard(cornerRadius: 14)
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(18)
                    .auroraGlassCard()
                }
                .padding(16)
                .padding(.bottom, 80)
            }
        }
        .navigationTitle("Data & Storage")
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.data, .gzip, .json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    container.importBackupFile(url: url)
                }
            case .failure(let error):
                container.activeErrorMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showExportSheet) {
            NavigationStack {
                ScrollView {
                    Text(backupText)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding()
                }
                .navigationTitle("Exported Backup")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showExportSheet = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showImportSheet) {
            NavigationStack {
                Form {
                    TextEditor(text: $backupText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 240)
                }
                .navigationTitle("Paste Backup JSON")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showImportSheet = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Restore") {
                            container.importBackupJSON(backupText)
                            showImportSheet = false
                        }
                    }
                }
            }
        }
    }
}
#endif
