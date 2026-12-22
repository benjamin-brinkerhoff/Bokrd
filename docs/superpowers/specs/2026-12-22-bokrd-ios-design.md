# Bokrd iOS Design Document

**Date:** 2026-12-22  
**Repository:** `benjamin-brinkerhoff/Bokrd` (private)  
**Reference Blueprint:** `andarcanum/Tadami-Aniyomi-fork` (`com.tadami.aurora`, Apache 2.0)

---

## 1. Intent & Why

Build **Bokrd**, a native iOS (SwiftUI) port of the **Aurora** reading experience from `andarcanum/Tadami-Aniyomi-fork`, focusing on **Manga and Novels (Ranobe)** first.

The goal is to preserve Tadami's Aurora UI polish and its extension-repo ecosystem on iOS **without** emulating a full Android OS and **without** requiring a jailbreak or JIT debugger for normal use.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals (v1)
1. **Aurora UI parity for reading:**
   - **Home Hub** (greeting header, hero card, recent blocks, manga/novel sections, Aurora action/card style toggles).
   - **Library** (unified manga + novel library, categories, filters, sorting, search, unread badges).
   - **Updates** (recent chapter releases across library items).
   - **Browse** (separate Manga and Novel source/extension tabs, repo management, global search).
   - **Title Card / Series Details** (cover/backdrop, synopsis, status, genres, Aurora action buttons, chapter list with read/downloaded/bookmark state).
   - **Manga Reader** (vertical webtoon/long-strip + paged LTR/RTL modes, chapter preloading, page progress).
   - **Novel Reader** (clean HTML/text rendering, font family/size/line-height/margins/theme controls, chapter navigation).
   - **More / Settings** (history, downloads queue, backup/restore, Aurora display customization, extension runtime settings, Cloudflare/WebView cookie manager).
2. **Novel Extension Repo Support (LNReader-style JS plugins):**
   - Decode standard LNReader-style plugin repository index JSONs.
   - Download, cache, and execute JS novel plugins natively on-device using Apple's `JavaScriptCore` framework (with native `fetch`/DOM/HTML-parsing shims).
3. **Manga Extension Repo Support (Mihon/Tadami APK repos via headless DEX translation layer):**
   - Decode standard Mihon/Keiyoushi/Tadami manga extension repo `index.min.json` files.
   - Download extension `.apk` files, extract `classes.dex` and manifest metadata, and run them through a **pure-interpreted, headless Dalvik/DEX VM** (no JIT required, no Android OS boot, no UI/GL/Vulkan shims).
   - Bridge the extension API surface directly to native iOS services (`OkHttp` → `URLSession`, `Jsoup` → `SwiftSoup`, `SharedPreferences` → `UserDefaults`, `android.net.Uri`/`Base64`, `WebView` Cloudflare/JS challenge resolver → `WKWebView`, `eu.kanade.tachiyomi.source.*`).
4. **Future-proof Runtime Boundary:**
   - All manga extension execution goes through a single `ExtensionRuntime` protocol so a future Husk-style `arm64-apple-ios` ART/JIT engine can plug in behind a **Runtime Mode** toggle (**Standard / No-JIT** vs. **ART / Enhanced**) without changing UI, storage, or reader code.
5. **Local persistence & offline support:**
   - SQLite (via GRDB) for library entries, chapters, categories, reading history, repos, installed extensions, and download queue metadata.
   - Offline downloads for manga chapters (images/CBZ) and novel chapters (HTML/text).
   - Local JSON backup/restore compatible with Bokrd's schema.
6. **Build & CI on Linux-authored repo:**
   - Swift Package Manager (SPM) modules for pure Swift core logic (DEX interpreter, repo decoders, domain models, JS bridge contracts) so core logic can be built and unit-tested cleanly.
   - GitHub Actions workflow on `macos-latest` to generate/build the Xcode iOS project and produce an unsigned `.ipa` artifact for sideloading (AltStore / SideStore / TrollStore).

### Non-Goals (v1)
- **Anime, video player, and Reels (`AnimeFeedSource`)** — deferred until after Manga + Novels are solid.
- **Full Android OS / QEMU emulation** — explicitly out of scope.
- **Native `.so` library loading** inside APKs — manga extensions almost never ship `.so` code; unsupported APKs fail gracefully with a clear compatibility message.
- **Shipping preinstalled third-party sources or content** — mirroring Tadami's disclaimer, Bokrd ships with zero preinstalled repos/sources.
- **Google Drive cloud sync & external tracker OAuth (AniList/MAL)** — deferred past v1 (data model keeps tracking fields optional so it can be added cleanly later).

### Anti-Goals (what would make this fail even if it compiles)
- Requiring JIT or a debugger just to browse repos or read manga.
- Coupling UI screens directly to the DEX interpreter (preventing future ART/JIT or native source backends).
- Crashing the app when an extension APK uses an unsupported Java/Android API (must return typed errors and isolate extension state).

---

## 3. Constraints

- **Authoring environment:** Remote Linux VM (no Xcode, no macOS, no iOS Simulator). iOS `.xcodeproj` compilation and UI verification happen via GitHub Actions `macos-latest` runners or a user's Mac.
- **Reference repo:** `andarcanum/Tadami-Aniyomi-fork` is Kotlin/Jetpack Compose (`app`, `domain`, `data`, `core`, `source-api`, `presentation-core`). We keep `benjamin-brinkerhoff/Bokrd` clean rather than forking it, referencing the Android repo for Aurora layout, tokens, and `source-api` contracts.
- **iOS platform rules:**
  - Pure SwiftUI + UIKit interop (where `WKWebView` or reader gesture handling benefits from it).
  - Minimum deployment target: **iOS 17.0**.
  - Distribution target: sideloading (unsigned `.ipa` / Xcode local signing) with standard entitlements (no jailbreak, no JIT entitlement required for v1).
- **Legal/Content:** No bundled sources, extensions, or copyrighted media.

---

## 4. Approaches Considered

| Approach | Summary | Trade-offs | Decision |
| --- | --- | --- | --- |
| **A. Headless DEX interpreter + `JavaScriptCore` behind `ExtensionRuntime`** | Pure-interpreted Dalvik/DEX VM for manga APKs with native Swift shims (`URLSession`, `SwiftSoup`, `UserDefaults`, `WKWebView`), plus `JavaScriptCore` for LNReader JS novel repos. Clean `ExtensionRuntime` protocol leaves a pluggable slot for ART/JIT later. | 100% on-device, works without JIT, tiny binary, realistic to build & test incrementally on Linux. Exotic APKs using heavy reflection/custom crypto may need extra shims over time. | **Picked (Option A)** |
| **B. Full Husk-style ART runtime on `arm64-apple-ios`** | Compile AOSP ART for iOS with real `kotlin-stdlib`/`OkHttp`/`Jsoup` JARs and an internal interpreter/JIT flag. | Highest out-of-the-box APK compatibility, but massive standalone C++/LLVM toolchain project and heavy binary; impractical to build/debug v1 without local macOS/Xcode hardware. | Deferred as future pluggable backend |
| **C. Both runtimes side by side behind a JIT toggle** | Implement both (A) and (B) simultaneously. | Doubles VM + host bridge maintenance (`OkHttp`, `Jsoup`, `source-api`, cookies, WebView) for minimal speed benefit on network-bound scrapers. | Rejected |
| **D. JS/WASM plugins only (no on-device APKs)** | Aidoku-style WASM/JS for manga + `JavaScriptCore` for novels. | Fastest path to a polished reader, but cannot install raw Mihon/Tadami `.apk` repos on-device. | Rejected (user wants APK repo support) |

---

## 5. Architecture & Technical Design

### 5.1 Repository Layout

```text
Bokrd/
├── Package.swift                      # SPM packages testable on Linux & macOS
├── Sources/
│   ├── BokrdDomain/                   # Models (MediaItem, Chapter, Page, Repo, Category, History) & repository protocols
│   ├── BokrdData/                     # SQLite (GRDB) persistence, migrations, backup/restore JSON
│   ├── BokrdExtensionAPI/             # ExtensionRuntime protocol, Source descriptors, typed errors
│   ├── BokrdRepoDecoder/              # Mihon/Tadami index.min.json & LNReader plugin index decoders
│   ├── BokrdDexVM/                    # Headless DEX parser, bytecode interpreter, class/method loader, runtime heap
│   ├── BokrdAndroidShims/             # Native shims: OkHttp, Jsoup, Uri, Base64, SharedPreferences, source-api classes
│   ├── BokrdNovelJS/                  # LNReader JS plugin host (JavaScriptCore on Apple; mockable adapter for Linux tests)
│   └── BokrdAppUI/                    # SwiftUI Aurora views (Home, Library, Updates, Browse, TitleCard, Readers, More)
├── App/
│   ├── BokrdApp.swift                 # iOS app entry point & DI container
│   ├── Assets.xcassets/
│   └── Info.plist
├── Tests/
│   ├── BokrdRepoDecoderTests/
│   ├── BokrdDexVMTests/               # Unit tests executing real compiled .dex bytecode fixtures
│   ├── BokrdAndroidShimsTests/
│   └── BokrdDataTests/
├── project.yml                        # XcodeGen spec to generate Bokrd.xcodeproj cleanly in CI
└── .github/workflows/ios-build.yml    # macos-latest workflow: swift test + xcodegen + xcodebuild -> unsigned .ipa
```

*Note on Linux testability:* `BokrdDomain`, `BokrdRepoDecoder`, `BokrdDexVM`, and pure-Swift parts of `BokrdAndroidShims` avoid UIKit/SwiftUI/JavaScriptCore imports behind `#if canImport(...)` so their unit tests run natively on Linux as well as macOS.

### 5.2 Core Extension Architecture

```text
                    ┌──────────────────────────────────────────┐
                    │         BokrdAppUI / ViewModels          │
                    │  (Aurora Home, Library, Browse, Readers) │
                    └────────────────────┬─────────────────────┘
                                         │
                    ┌────────────────────▼─────────────────────┐
                    │         ExtensionManager (Swift)         │
                    │   Repo index sync · Install · Update     │
                    └───┬──────────────────────────────────┬───┘
                        │ Manga (.apk)                     │ Novels (.js)
           ┌────────────▼────────────┐        ┌────────────▼────────────┐
           │   ExtensionRuntime      │        │   NovelPluginRuntime    │
           │  (protocol boundary)    │        │    (JavaScriptCore)     │
           └───┬─────────────────┬───┘        └────────────┬────────────┘
               │ Standard        │ Enhanced (future)       │
    ┌──────────▼──────────┐ ┌────▼─────────────┐  ┌────────▼────────────┐
    │   DexExtensionVM    │ │ ArtJitRuntime    │  │ LNReader JS Shims   │
    │ (Pure interpreter)  │ │ (Stub / Slot)    │  │ fetch, cheerio/DOM, │
    └──────────┬──────────┘ └──────────────────┘  │ storage, base64     │
               │                                  └─────────────────────┘
    ┌──────────▼──────────────────────────────┐
    │        Native iOS Host Shims            │
    │ URLSession · SwiftSoup · UserDefaults   │
    │ WKWebView (Cloudflare) · CookieStore    │
    └─────────────────────────────────────────┘
```

#### `ExtensionRuntime` Contract (Manga)
- `loadExtension(from apkURL: URL) async throws -> [LoadedMangaSource]`
- `popular(sourceId: String, page: Int) async throws -> MediaPage`
- `latest(sourceId: String, page: Int) async throws -> MediaPage`
- `search(sourceId: String, query: String, page: Int, filters: [SourceFilter]) async throws -> MediaPage`
- `details(sourceId: String, item: MediaItem) async throws -> MediaItem`
- `chapters(sourceId: String, item: MediaItem) async throws -> [Chapter]`
- `pages(sourceId: String, chapter: Chapter) async throws -> [MangaPage]`
- `runtimeMode: ExtensionRuntimeMode` (`.standardInterpreter` | `.artEnhancedUnavailable`)

#### Headless DEX VM (`BokrdDexVM`) — Scope for v1
To keep the interpreter focused and reliable, v1 targets the exact bytecode subset produced by `kotlinc`/`d8` for Mihon/Tadami `source-api` 1.4/1.5 (`HttpSource` and `ParsedHttpSource`) manga extensions:
1. **ZIP/APK reader:** Extract `AndroidManifest.xml` (binary AXML parser for `package`, `versionName`, `versionCode`, `tachiyomi.extension.class`, `tachiyomi.extension.nsfw`) and `classes.dex` (supporting multi-dex `classes2.dex`, etc.). Also extract the APK signing certificate SHA-256 fingerprint when present (used for trust-change warnings).
2. **DEX binary parser:** Header, string table, type table, proto table, field table, method table, class defs, `code_item` instructions, try/catch tables, static field initializers (`<clinit>`).
3. **Register-based bytecode interpreter:** Core Dalvik opcodes (moves, returns, consts, field/array get/put, invokes direct/virtual/interface/static/super, branches, switches, arithmetic/bitwise, casts, instance-of/check-cast, new-instance/new-array/filled-new-array, monitor no-ops, exceptions/try-catch).
4. **`source-api` execution contract (v1):**
   - For standard `HttpSource` / `ParsedHttpSource` subclasses, the host invokes the extension's **`*Request` and `*Parse` methods directly** (running HTTP requests natively through `URLSession` and executing `okhttp3.Interceptor` chains when customized).
   - Provide minimal synchronous shims for `rx.Observable` / `rx.Single` (`just`, `map`, `flatMap`, `toBlocking`) and basic `kotlin.coroutines.Continuation` stubs for extensions that override `fetch*` or `get*` methods directly.
   - Full `SourceFactory` support for multi-language/multi-source extension APKs.
5. **Native-backed class registry (`BokrdAndroidShims`):**
   - `java.lang.*`: `Object`, `String`, `StringBuilder`, `StringBuffer`, `Integer`/`Long`/`Boolean`/`Double`/`Float`, `Exception`, `Throwable`, `Class` (basic name/field lookup).
   - `java.util.*` & `java.net.*`: `ArrayList`, `LinkedList`, `HashMap`, `LinkedHashMap`, `HashSet`, `Collections`, `Arrays`, `Iterator`, `Date`, `Calendar`, `Locale`, `TimeZone`, `Pattern`/`Matcher` (via Foundation Regex), `URLEncoder`/`URLDecoder`.
   - `kotlin.*`: Intrinsics (`checkNotNullParameter`, etc.), `Lazy`, `Pair`, `Triple`, `Ranges`, basic collections helpers.
   - **JSON (v1 bar):** `org.json.*` (`JSONObject`, `JSONArray`) and basic `com.google.gson.*` (`JsonParser`, `JsonElement`, `JsonObject`, `JsonArray`, `JsonPrimitive`) backed by Swift `JSONSerialization`. (`kotlinx.serialization` and custom `javax.crypto` ciphers are incremental v1.1 expansions.)
   - `okhttp3.*`: `OkHttpClient`, `Request`, `Request$Builder`, `Response`, `ResponseBody`, `Headers`, `HttpUrl`, `FormBody`, `MediaType`, `Call`, `CookieJar`, `Interceptor`, `Interceptor$Chain` — backed by `URLSession` + shared `HTTPCookieStorage`.
   - `org.jsoup.*`: `Jsoup`, `Document`, `Element`, `Elements` (CSS selectors, `text()`, `attr()`, `absUrl()`, `select()`, `selectFirst()`, `ownText()`) — backed by `SwiftSoup`.
   - `android.*`: `android.net.Uri`, `android.util.Base64`, `android.util.Log`, `android.content.SharedPreferences` (backed by namespaced `UserDefaults`), `android.app.Application` / `Context` stubs.
   - `eu.kanade.tachiyomi.source.*`: `Source`, `CatalogueSource`, `SourceFactory`, `HttpSource`, `ParsedHttpSource`, `ConfigurableSource`, `SManga`, `SChapter`, `Page`, `MangasPage`, `FilterList`, `Filter.*`, `network.GET`/`POST`/`Headers`.
6. **Cloudflare / WebView challenge flow (v1):** When `URLSession` detects a Cloudflare/bot challenge (e.g., HTTP 403/503 with challenge markers), the runtime **throws `ExtensionError.cloudflareRequired(url:sourceId:)`** rather than blocking the interpreter thread mid-call. The UI presents the in-app `WKWebView` sheet, stores solved cookies into the shared `HTTPCookieStorage`, and **retries the failed call** cleanly.
7. **Execution safety & trust:**
   - Per-call instruction budget / timeout to prevent infinite loops inside broken extensions from freezing the app, with typed `ExtensionError` reporting (`unsupportedOpcode`, `missingNativeClass`, `nativeLibraryRequired`, `networkError`, `cloudflareRequired`, `parseError`).
   - Extensions start as `trusted = false` until the user confirms the install/trust prompt. If a repo update changes an APK's signing fingerprint, Bokrd clears `trusted` and prompts the user again.

#### LNReader JS Plugin Host (`BokrdNovelJS`)
- Targets **LNReader v3** (`plugins.min.json` repository index + compiled CommonJS plugin bundles).
- Runs each plugin inside an isolated `JSContext` (`JavaScriptCore`) with:
  - Minimal **CommonJS `require()` module loader** providing built-in shims for `@libs/fetch` (`fetchApi`, `fetchText`, `fetchProto`), `@libs/filterInputs`, `@libs/defaultCover`, `@libs/novelStatus`, and `cheerio` (backed by `SwiftSoup`, plus basic `htmlparser2`-style helpers).
  - Async `Promise` / `setTimeout` pump backed by `URLSession` (sharing cookies with `WKWebView`).
  - Plugin metadata & contract mapping: `popularNovels`, `searchNovels`, `parseNovel`, `parseChapter`, `filters`.
  - Clean `NovelSource` adapter outputting the exact same `MediaItem` / `Chapter` domain types used by Manga.

### 5.3 Aurora UI Design (`BokrdAppUI`)

Grounded in `andarcanum/Tadami-Aniyomi-fork`'s screenshots and `presentation/` structure:
- **Theme:** Dark/Aurora palette with deep charcoal surfaces, soft translucent/glass cards, subtle accent gradients, rounded cover thumbnails, and user-toggleable Aurora display preferences (Home recent card style, Home action button style, Title card action button style).
- **Root Tab Bar (5 tabs):**
  1. **Home** — Greeting header, featured hero card (continue reading), "Recently Read" horizontal carousel, Manga & Novel quick-jump sections.
  2. **Library** — Unified Manga + Novel grid/list with category chips, media type filter (`All` / `Manga` / `Novels`), unread badge counts, search & sort sheet.
  3. **Updates** — Chronological chapter updates feed grouped by day with quick read/download actions.
  4. **Browse** — Segmented tabs: **Manga Sources**, **Novel Sources**, **Extensions** (install/update from added repos), and **Global Search**.
  5. **More** — **History**, **Downloads**, **Categories**, **Extension Repos**, **Backup & Restore**, **Settings** (Appearance/Aurora toggles, Reader settings, Runtime Mode).
- **Modal / Pushed Screens:**
  - **Title Card (Series Details)** — Hero backdrop + cover, title/author/status/genres, Aurora action buttons (Add to Library, Continue, WebView, Refresh), filterable/sortable chapter list.
  - **Manga Reader** — Vertical long-strip scroll + Paged LTR/RTL, tap zones, chapter switcher, reading progress persistence.
  - **Novel Reader** — Clean typography view with customizable font, size, line spacing, margins, and reading themes (Light / Sepia / Dark / AMOLED).
  - **WebView Sheet** — In-app `WKWebView` for viewing source pages and solving Cloudflare challenges.

### 5.4 Data Model (`BokrdDomain` & `BokrdData`)
- **Deterministic `sourceId` identity:** Manga sources use Mihon/Tadami's exact 64-bit MD5 formula (`md5("\(name.lowercased())/\(lang)/\(versionId)")`, first 8 bytes masked with `0x7fffffffffffffff`, unless the extension overrides `id` directly). Novel sources use a stable deterministic hash of the LNReader plugin ID + repo kind. This keeps library entries, history, and backups stable across extension updates and future runtime swaps.
- `MediaItem`: `id`, `sourceId`, `mediaType` (`.manga` | `.novel`), `url`, `title`, `author`, `artist`, `description`, `genre`, `status`, `thumbnailUrl`, `favorite`, `lastReadAt`, `updatedAt`.
- `Chapter`: `id`, `mediaItemId`, `url`, `name`, `chapterNumber`, `dateUpload`, `scanlator`, `read`, `bookmark`, `lastPageRead` (page index for manga or scroll ratio for novel), `downloaded`.
- `Category`: `id`, `name`, `sortOrder`, `defaultMediaType`.
- `ExtensionRepo`: `id`, `name`, `indexUrl`, `kind` (`.mangaApk` | `.novelJs`), `enabled`, `lastSyncedAt`.
- `InstalledExtension`: `id`, `repoId`, `kind`, `packageName`, `name`, `lang`, `versionName`, `versionCode`, `nsfw`, `signatureSha256`, `localPath`, `enabled`, `trusted`.
- `HistoryEntry`: `id`, `chapterId`, `mediaItemId`, `readAt`, `durationSeconds`.

---

## 6. Decisions Left to the Builder

- Exact Swift package dependency versions (GRDB, SwiftSoup, ZIPFoundation) compatible with both iOS 17 and Swift 6/5.10 toolchain in `macos-latest` GitHub Actions.
- Detailed Aurora color tokens, spacing scale, and SF Symbols mappings matching `andarcanum/Tadami-Aniyomi-fork`'s screenshots.
- Exact internal bytecode representation (direct struct array vs. decoded IR) inside `BokrdDexVM`, as long as it passes the opcode and fixture test suite.
- Order of incremental shim expansion for complex Kotlin/RxJava/kotlinx.serialization patterns discovered when testing against real manga extension APKs.

---

## 7. Verification Strategy

1. **Automated Unit Tests (`swift test` on Linux & macOS):**
   - `BokrdRepoDecoderTests`: decode real-shaped Mihon/Tadami `index.min.json` and LNReader plugin index JSONs.
   - `BokrdDexVMTests`: parse binary AXML/DEX and execute compiled `.dex` fixtures covering arithmetic, control flow, objects, inheritance, exceptions, `StringBuilder`, collections, and a mock `ParsedHttpSource` implementation calling shimmed `OkHttp` + `Jsoup`.
   - `BokrdDataTests`: SQLite schema creation, CRUD for library/chapters/categories/repos, backup/restore round-trip.
2. **CI Build (`macos-latest` GitHub Actions):**
   - Run `swift test`, generate `Bokrd.xcodeproj` via XcodeGen, compile iOS app target (`CODE_SIGNING_ALLOWED=NO`), and upload unsigned `Bokrd.ipa` artifact.
3. **Device / Sideload Check:**
   - User installs the CI-built `.ipa` via AltStore/SideStore, adds a manga repo and an LNReader novel repo, verifies Aurora UI navigation, searches, opens Title Card, and reads a chapter from both a novel JS plugin and a manga APK extension.
