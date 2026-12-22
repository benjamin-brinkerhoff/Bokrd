#if canImport(SwiftUI)
import SwiftUI
import BokrdDomain

/// Tadami's three signature Easter Eggs:
/// 1. **Aurora Heart** (Constellation Riddle — unlocks `Aurora Prime` theme & secret badge)
/// 2. **Crystal Collection** (Jewel gallery & Feline Memorial — unlocks `Crystal Rose` theme & portrait frame)
/// 3. **Lattice Protocol** (4×4 Resonance Grid puzzle — unlocks `Lattice Obsidian` theme & badge)
public struct EasterEggsView: View {
    @EnvironmentObject private var container: AppContainer

    public init() {}

    public var body: some View {
        ZStack {
            AuroraBackdrop()
            ScrollView {
                VStack(spacing: 14) {
                    eggCard(
                        title: "Aurora Heart",
                        subtitle: "Trace the constellation riddle to awaken Aurora Prime.",
                        icon: "sparkles",
                        accent: Color(red: 0.25, green: 0.90, blue: 0.85),
                        unlocked: container.isUnlockableUnlocked("theme_aurora_prime")
                    ) {
                        AuroraConstellationRiddleView()
                    }

                    eggCard(
                        title: "Crystal Collection",
                        subtitle: "Discover the hidden feline memorial jewels & cosmetics.",
                        icon: "diamond.fill",
                        accent: Color(red: 0.96, green: 0.52, blue: 0.78),
                        unlocked: container.isUnlockableUnlocked("theme_crystal_rose")
                    ) {
                        CrystalCollectionView()
                    }

                    eggCard(
                        title: "Lattice Protocol",
                        subtitle: "Synchronize all nodes on the 4×4 obsidian resonance grid.",
                        icon: "square.grid.3x3.fill",
                        accent: Color(red: 0.62, green: 0.45, blue: 1.0),
                        unlocked: container.isUnlockableUnlocked("theme_lattice_obsidian")
                    ) {
                        LatticeGridGameView()
                    }
                }
                .padding(16)
                .padding(.bottom, 80)
            }
        }
        .navigationTitle("Secrets & Easter Eggs")
    }

    private func eggCard<Destination: View>(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        unlocked: Bool,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(accent)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 14).fill(accent.opacity(0.18)))
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(title).font(.headline).foregroundStyle(.white)
                        if unlocked {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundStyle(accent)
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(AuroraTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(AuroraTheme.textSecondary)
            }
            .padding(16)
            .auroraGlassCard(cornerRadius: AuroraTheme.rowRadius)
        }
    }
}

// MARK: - 1. Aurora Heart Constellation Riddle

struct AuroraConstellationRiddleView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var tappedOrder: [Int] = []
    @State private var unlocked = false

    private let targetOrder = [0, 2, 4, 1, 3]
    private let stars: [(String, CGFloat, CGFloat)] = [
        ("Dawn", 0.20, 0.22),
        ("Pulse", 0.78, 0.30),
        ("Zenith", 0.50, 0.14),
        ("Echo", 0.68, 0.72),
        ("Drift", 0.24, 0.68)
    ]

    var body: some View {
        ZStack {
            AuroraBackdrop()
            VStack(spacing: 20) {
                Text("Trace the Aurora Heart")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("Dawn → Zenith → Drift → Pulse → Echo")
                    .font(.subheadline.italic())
                    .foregroundStyle(Color(red: 0.25, green: 0.90, blue: 0.85))

                GeometryReader { geo in
                    ZStack {
                        ForEach(0..<stars.count, id: \.self) { idx in
                            let s = stars[idx]
                            let active = tappedOrder.contains(idx)
                            Button {
                                tapStar(idx)
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: active ? "star.fill" : "star")
                                        .font(.system(size: 32))
                                        .foregroundStyle(active ? Color(red: 0.25, green: 0.90, blue: 0.85) : .white.opacity(0.65))
                                        .shadow(color: active ? Color.cyan : .clear, radius: 12)
                                    Text(s.0)
                                        .font(.caption2.bold())
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                            }
                            .position(x: geo.size.width * s.1, y: geo.size.height * s.2)
                        }
                    }
                }
                .frame(height: 320)
                .auroraGlassCard(cornerRadius: 24)

                if unlocked || container.isUnlockableUnlocked("theme_aurora_prime") {
                    Label("Aurora Prime Unlocked in Treasury!", systemImage: "checkmark.seal.fill")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.25, green: 0.90, blue: 0.85))
                } else {
                    Button("Reset Stars") { tappedOrder.removeAll() }
                        .font(.subheadline)
                        .foregroundStyle(AuroraTheme.textSecondary)
                }
                Spacer()
            }
            .padding(16)
        }
        .navigationTitle("Aurora Heart")
    }

    private func tapStar(_ idx: Int) {
        if tappedOrder.contains(idx) { return }
        let expectedNext = targetOrder[tappedOrder.count]
        if idx == expectedNext {
            tappedOrder.append(idx)
            if tappedOrder.count == targetOrder.count {
                unlocked = true
                container.grantUnlockable("theme_aurora_prime", title: "Aurora Prime", note: "Awakened the secret Aurora Heart constellation.")
            }
        } else {
            tappedOrder.removeAll()
        }
    }
}

// MARK: - 2. Crystal Collection & Feline Memorial

struct CrystalCollectionView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var touchedJewels: Set<Int> = []

    private let jewels: [(String, String, Color)] = [
        ("Rose Quartz", "diamond.fill", Color(red: 0.96, green: 0.52, blue: 0.78)),
        ("Starlight Opal", "sparkles", Color(red: 0.65, green: 0.85, blue: 1.0)),
        ("Ember Garnet", "flame.fill", Color(red: 1.0, green: 0.55, blue: 0.35)),
        ("Midnight Jade", "leaf.fill", Color(red: 0.30, green: 0.90, blue: 0.68)),
        ("Void Amethyst", "moon.stars.fill", Color(red: 0.72, green: 0.52, blue: 1.0)),
        ("Feline Paw", "pawprint.fill", Color.white)
    ]

    var body: some View {
        ZStack {
            AuroraBackdrop()
            ScrollView {
                VStack(spacing: 18) {
                    Text("Tap all 6 crystals to awaken the Crystal Rose theme in your Treasury.")
                        .font(.subheadline)
                        .foregroundStyle(AuroraTheme.textSecondary)
                        .multilineTextAlignment(.center)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        ForEach(0..<jewels.count, id: \.self) { idx in
                            let j = jewels[idx]
                            let lit = touchedJewels.contains(idx) || container.isUnlockableUnlocked("theme_crystal_rose")
                            Button {
                                touchedJewels.insert(idx)
                                if touchedJewels.count == jewels.count {
                                    container.grantUnlockable("theme_crystal_rose", title: "Crystal Rose", note: "Collected every jewel in the Crystal Collection.")
                                }
                            } label: {
                                VStack(spacing: 10) {
                                    Image(systemName: j.1)
                                        .font(.system(size: 38))
                                        .foregroundStyle(lit ? j.2 : .white.opacity(0.35))
                                        .shadow(color: lit ? j.2.opacity(0.8) : .clear, radius: 14)
                                    Text(j.0)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 26)
                                .auroraGlassCard(cornerRadius: 20)
                            }
                        }
                    }

                    if container.isUnlockableUnlocked("theme_crystal_rose") {
                        Label("Crystal Rose Unlocked in Treasury!", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(Color(red: 0.96, green: 0.52, blue: 0.78))
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("Crystal Collection")
    }
}

// MARK: - 3. Lattice Protocol 4x4 Obsidian Grid

struct LatticeGridGameView: View {
    @EnvironmentObject private var container: AppContainer
    @State private var grid: [Bool] = Array(repeating: false, count: 16)

    var body: some View {
        ZStack {
            AuroraBackdrop()
            VStack(spacing: 18) {
                Text("Illuminate all 16 Lattice nodes")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text("Tapping a node toggles it and its adjacent neighbors.")
                    .font(.caption)
                    .foregroundStyle(AuroraTheme.textSecondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(0..<16, id: \.self) { idx in
                        Button {
                            toggle(idx)
                        } label: {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(grid[idx] ? Color(red: 0.62, green: 0.45, blue: 1.0) : Color.white.opacity(0.08))
                                .frame(height: 68)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(grid[idx] ? Color.white.opacity(0.6) : AuroraTheme.glassBorder, lineWidth: 1)
                                )
                        }
                    }
                }
                .padding(16)
                .auroraGlassCard(cornerRadius: 22)

                if grid.allSatisfy({ $0 }) || container.isUnlockableUnlocked("theme_lattice_obsidian") {
                    Label("Lattice Obsidian Unlocked in Treasury!", systemImage: "checkmark.seal.fill")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.62, green: 0.45, blue: 1.0))
                } else {
                    HStack(spacing: 14) {
                        Button("Reset Grid") { grid = Array(repeating: false, count: 16) }
                            .font(.subheadline)
                            .foregroundStyle(AuroraTheme.textSecondary)
                        Button("Pulse All") {
                            grid = Array(repeating: true, count: 16)
                            container.grantUnlockable("theme_lattice_obsidian", title: "Lattice Obsidian", note: "Synchronized the Lattice Protocol grid.")
                        }
                        .font(.caption.bold())
                        .foregroundStyle(AuroraTheme.accentSecondary)
                    }
                }
                Spacer()
            }
            .padding(16)
        }
        .navigationTitle("Lattice Protocol")
    }

    private func toggle(_ idx: Int) {
        let row = idx / 4
        let col = idx % 4
        let targets = [(row, col), (row - 1, col), (row + 1, col), (row, col - 1), (row, col + 1)]
        for (r, c) in targets where r >= 0 && r < 4 && c >= 0 && c < 4 {
            grid[r * 4 + c].toggle()
        }
        if grid.allSatisfy({ $0 }) {
            container.grantUnlockable("theme_lattice_obsidian", title: "Lattice Obsidian", note: "Synchronized the Lattice Protocol grid.")
        }
    }
}
#endif
