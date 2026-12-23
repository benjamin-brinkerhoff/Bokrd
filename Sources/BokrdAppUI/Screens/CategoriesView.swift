#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

public struct CategoriesView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var showAdd = false
    @State private var newName = ""
    @State private var newType: MediaType = .manga

    public init() {}

    public var body: some View {
        ZStack {
            AuroraBackdrop()
            VStack(spacing: 12) {
                Button { showAdd = true } label: {
                    Label("New Category", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(AuroraTheme.pillGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(.horizontal, 16)

                if container.categories.isEmpty {
                    Spacer()
                    Text("No custom categories yet.")
                        .font(.subheadline)
                        .foregroundStyle(AuroraTheme.textSecondary)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(container.categories) { cat in
                                HStack {
                                    Image(systemName: "folder.fill")
                                        .foregroundStyle(AuroraTheme.accent)
                                    VStack(alignment: .leading) {
                                        Text(cat.name).font(.headline).foregroundStyle(.white)
                                        if let t = cat.defaultMediaType {
                                            Text(t.rawValue.capitalized)
                                                .font(.caption)
                                                .foregroundStyle(AuroraTheme.textSecondary)
                                        }
                                    }
                                    Spacer()
                                    Button(role: .destructive) {
                                        container.deleteCategory(cat)
                                    } label: {
                                        Image(systemName: "trash").font(.caption)
                                    }
                                }
                                .padding(14)
                                .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 80)
                    }
                }
            }
            .padding(.top, 8)
        }
        .navigationTitle("Categories")
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("Category Name", text: $newName)
                    Picker("Default Type", selection: $newType) {
                        Text("Manga").tag(MediaType.manga)
                        Text("Novel").tag(MediaType.novel)
                    }
                }
                .navigationTitle("New Category")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            container.createCategory(name: newName, defaultMediaType: newType)
                            newName = ""
                            showAdd = false
                        }
                    }
                }
            }
        }
    }
}
#endif
