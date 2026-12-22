# Bokrd iOS Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Bokrd v1, a native iOS (SwiftUI) port of `andarcanum/Tadami-Aniyomi-fork`'s Aurora reading experience for Manga and Novels, featuring a headless pure-interpreted DEX VM for Mihon/Tadami manga APK extensions and a `JavaScriptCore` host for LNReader v3 JS novel plugins.

**Architecture:** Modular Swift Package Manager architecture separating domain models (`BokrdDomain`), persistence (`BokrdData`), extension contracts (`BokrdExtensionAPI`), repo index decoders (`BokrdRepoDecoder`), the Dalvik/DEX VM (`BokrdDexVM`), native Android/Tachiyomi shims (`BokrdAndroidShims`), the LNReader v3 JS plugin host (`BokrdNovelJS`), and the SwiftUI Aurora interface (`BokrdAppUI`). All manga APK execution sits behind `ExtensionRuntime` so a future `arm64-apple-ios` ART/JIT runtime can plug in without modifying UI, storage, or readers.

**Tech Stack:** Swift 5.10 / SwiftUI, iOS 17.0+, SPM, GRDB (SQLite), SwiftSoup (HTML parsing / cheerio backing), ZIPFoundation (APK extraction), JavaScriptCore (LNReader v3 plugins), WebKit (`WKWebView` Cloudflare solver), XcodeGen + GitHub Actions `macos-latest`.

**Spec:** [2026-12-22-bokrd-ios-design.md](../specs/2026-12-22-bokrd-ios-design.md)

## Global Constraints

- Minimum iOS deployment target: **iOS 17.0**
- Standard sideloading entitlements only: **no jailbreak and no JIT entitlement required** for v1
- **Zero preinstalled third-party sources, extensions, or copyrighted media**
- **Linux testability:** `BokrdDomain`, `BokrdExtensionAPI`, `BokrdRepoDecoder`, `BokrdDexVM`, and pure-Swift portions of `BokrdAndroidShims` guard Apple-only imports (`UIKit`, `SwiftUI`, `WebKit`, `JavaScriptCore`) behind `#if canImport(...)` so `swift test` runs on both Linux and macOS
- **Deterministic `sourceId`:** Manga sources use Mihon/Tadami's exact 64-bit MD5 formula (`md5("\(name.lowercased())/\(lang)/\(versionId)")`, first 8 bytes big-endian masked with `0x7fffffffffffffff`, unless the source overrides `id`)
- **Trust semantics:** Newly installed extensions default to `trusted = false` until user confirmation; if an update changes `signatureSha256`, reset `trusted = false` and re-prompt
- **Cloudflare handling:** Never block the DEX interpreter or `JSContext` thread mid-call; throw `ExtensionError.cloudflareRequired(url:sourceId:)` so UI opens `WKWebView`, saves cookies to shared `HTTPCookieStorage`, and retries
- **Local VM note:** `swift` is not preinstalled in the current Linux container; unit tests should be executed after installing Swift or via the `macos-latest` GitHub Actions workflow (`swift test`)

## Review Focus

1. **Multi-dex and malformed/truncated APK inputs:** `ApkReader` encountering `classes2.dex`, missing `AndroidManifest.xml`, or a truncated ZIP must return a typed `ExtensionError` instead of crashing or silently returning zero sources.
2. **APK signing key change on extension update:** Updating an installed extension with a different `signatureSha256` must clear `trusted = false` in `BokrdData` while preserving existing `sourceId`, library entries, and reading history.
3. **Infinite loop / runaway bytecode in an extension APK:** `DexInterpreter` must stop cleanly when the per-call instruction budget is exceeded and throw `ExtensionError.executionLimitExceeded` instead of hanging the app.
4. **Cloudflare 403/503 challenge during request:** Both `BokrdAndroidShims` (`OkHttpClient`) and `BokrdNovelJS` (`@libs/fetch`) must detect challenge markers (`cf-mitigated`, `Just a moment...`) and surface `ExtensionError.cloudflareRequired(url:sourceId:)` rather than passing an HTML challenge page to the parser.
5. **LNReader v3 plugin calling unsupported `require()` module:** `NovelJSContext` must throw a descriptive typed `ExtensionError.missingNativeModule` rather than crashing `JavaScriptCore` with an unhandled `JSValue` exception.

---

### Task 1: SPM Package, XcodeGen Spec, and macOS CI Workflow

**Files:**
- Create: `Package.swift`
- Create: `project.yml`
- Create: `.github/workflows/ios-build.yml`
- Create: `App/Info.plist`
- Create: `App/BokrdApp.swift` (minimal compiling entry point; full DI wiring in Task 9)
- Create: `.gitignore`

**Interfaces:**
- Produces: SwiftPM targets `BokrdDomain`, `BokrdExtensionAPI`, `BokrdRepoDecoder`, `BokrdData`, `BokrdDexVM`, `BokrdAndroidShims`, `BokrdNovelJS`, `BokrdAppUI` and matching test targets.

- [ ] **Step 1: Create `Package.swift` defining all 8 library targets and 4 core test targets**
  - Declare `platforms: [.iOS(.v17), .macOS(.v14)]`, dependencies (`GRDB.swift`, `SwiftSoup`, `ZIPFoundation`), and exact target dependency graph matching the spec's repository layout.
- [ ] **Step 2: Create `project.yml` (XcodeGen) targeting iOS 17.0 with `App/BokrdApp.swift`, `App/Info.plist`, and local package reference `.`**
- [ ] **Step 3: Create `.github/workflows/ios-build.yml` running on `macos-latest`**
  - Steps: checkout, `swift test`, install XcodeGen (`brew install xcodegen`), `xcodegen generate`, `xcodebuild -scheme Bokrd -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO`, package `Payload/Bokrd.app` into `Bokrd.ipa`, upload artifact.
- [ ] **Step 4: Create `App/Info.plist`, minimal `App/BokrdApp.swift`, and `.gitignore`**
- [ ] **Step 5: Verify YAML/JSON syntax and commit**
  - Run: `python3 -c "import yaml; yaml.safe_load(open('.github/workflows/ios-build.yml')); yaml.safe_load(open('project.yml'))"`
  - Commit: `git add -A && git commit -m "build: scaffold SPM package, XcodeGen spec, and iOS CI workflow"`

---

### Task 2: `BokrdDomain` Models and Deterministic `SourceID`

**Files:**
- Create: `Sources/BokrdDomain/Models.swift`
- Create: `Sources/BokrdDomain/SourceID.swift`
- Create: `Sources/BokrdDomain/AuroraPreferences.swift`
- Create: `Tests/BokrdRepoDecoderTests/SourceIDTests.swift` (or `Tests/BokrdDomainTests/SourceIDTests.swift` — add target in `Package.swift`)

**Interfaces:**
- Produces:
  - `MediaType` (`.manga`, `.novel`), `MediaStatus` (`.unknown`, `.ongoing`, `.completed`, `.licensed`, `.publishingFinished`, `.cancelled`, `.onHiatus`)
  - `MediaItem`, `Chapter`, `MangaPage`, `Category`, `ExtensionRepo`, `RepoKind` (`.mangaApk`, `.novelJs`), `InstalledExtension`, `HistoryEntry`, `DownloadTask`
  - `AuroraPreferences` (`homeRecentCardStyle`, `homeActionButtonStyle`, `titleCardActionButtonStyle`, `novelReaderTheme`, `novelFontSize`, `mangaReadingMode`)
  - `SourceID.manga(name: String, lang: String, versionId: Int) -> Int64`
  - `SourceID.novel(pluginId: String, lang: String) -> Int64`

- [ ] **Step 1: Write failing unit tests for `SourceID.manga` and `SourceID.novel`**
  - Verify exact deterministic 64-bit MD5 output for a known `(name, lang, versionId)` tuple, case-insensitivity of `name`, and non-negative masking (`& 0x7fffffffffffffff`).
  - Verify `SourceID.novel` produces stable positive 64-bit IDs across calls.
- [ ] **Step 2: Implement `Models.swift`, `AuroraPreferences.swift`, and `SourceID.swift`**
  - Use a pure-Swift RFC 1321 MD5 implementation (or `CryptoKit.Insecure.MD5` on Apple with pure-Swift fallback on Linux) so `SourceID` works identically on Linux and iOS with zero platform drift.
- [ ] **Step 3: Run `swift test --filter SourceIDTests` (when Swift toolchain available) and commit**
  - Commit: `git commit -m "feat(domain): add core models, Aurora preferences, and deterministic SourceID"`

---

### Task 3: `BokrdExtensionAPI` Contracts and Typed Errors

**Files:**
- Create: `Sources/BokrdExtensionAPI/ExtensionError.swift`
- Create: `Sources/BokrdExtensionAPI/SourceTypes.swift`
- Create: `Sources/BokrdExtensionAPI/ExtensionRuntime.swift`
- Create: `Sources/BokrdExtensionAPI/NovelPluginRuntime.swift`

**Interfaces:**
- Consumes: `BokrdDomain` (`MediaItem`, `Chapter`, `MangaPage`, `MediaType`)
- Produces:
  - `ExtensionRuntimeMode` (`.standardInterpreter`, `.artEnhancedUnavailable`)
  - `LoadedMangaSource` (`id: Int64`, `name: String`, `lang: String`, `baseUrl: String`, `supportsLatest: Bool`, `isNsfw: Bool`)
  - `LoadedNovelSource` (`id: Int64`, `name: String`, `lang: String`, `siteUrl: String`, `iconUrl: String?`)
  - `MediaPage` (`items: [MediaItem]`, `hasNextPage: Bool`)
  - `SourceFilter` (`.text`, `.checkbox`, `.select`, `.triState`, `.sort`, `.group`)
  - `ExtensionError`: `.unsupportedOpcode(UInt8)`, `.missingNativeClass(String)`, `.missingNativeModule(String)`, `.nativeLibraryRequired(String)`, `.malformedPackage(String)`, `.executionLimitExceeded(Int)`, `.networkError(Int?, String)`, `.cloudflareRequired(url: URL, sourceId: Int64)`, `.parseError(String)`, `.untrustedExtension(String)`, `.runtimeUnavailable(ExtensionRuntimeMode)`
  - `protocol ExtensionRuntime: Sendable` with `runtimeMode`, `loadExtension(from:)`, `popular(sourceId:page:)`, `latest(sourceId:page:)`, `search(sourceId:query:page:filters:)`, `details(sourceId:item:)`, `chapters(sourceId:item:)`, `pages(sourceId:chapter:)`
  - `protocol NovelPluginRuntime: Sendable` with `loadPlugin(from:metadata:)`, `popular(sourceId:page:)`, `search(sourceId:query:page:)`, `details(sourceId:item:)`, `chapters(sourceId:item:)`, `chapterContent(sourceId:chapter:)`
  - `ArtJitRuntimeStub: ExtensionRuntime` returning `.runtimeUnavailable(.artEnhancedUnavailable)` (the pluggable slot for a future Husk-style ART backend)

- [ ] **Step 1: Create `ExtensionError.swift`, `SourceTypes.swift`, `ExtensionRuntime.swift`, and `NovelPluginRuntime.swift`**
- [ ] **Step 2: Commit**
  - Commit: `git commit -m "feat(extension-api): define ExtensionRuntime, NovelPluginRuntime, and typed errors"`

---

### Task 4: `BokrdRepoDecoder` for Mihon/Tadami & LNReader v3 Indexes

**Files:**
- Create: `Sources/BokrdRepoDecoder/MangaRepoDecoder.swift`
- Create: `Sources/BokrdRepoDecoder/NovelRepoDecoder.swift`
- Test: `Tests/BokrdRepoDecoderTests/RepoDecoderTests.swift`

**Interfaces:**
- Consumes: `BokrdDomain` (`RepoKind`)
- Produces:
  - `MangaRepoEntry` (`name`, `pkg`, `apk`, `lang`, `code`, `version`, `nsfw`, `sources: [MangaRepoSource]`)
  - `MangaRepoDecoder.decode(data: Data, repoBaseURL: URL) throws -> [MangaRepoEntry]` (derives full APK download URLs from `repoBaseURL` + `apk` filename)
  - `NovelRepoEntry` (`id`, `name`, `site`, `lang`, `version`, `url`, `iconUrl`)
  - `NovelRepoDecoder.decode(data: Data, repoBaseURL: URL) throws -> [NovelRepoEntry]` (handles LNReader v3 `plugins.min.json` flat array and dict-grouped-by-lang forms)

- [ ] **Step 1: Write failing tests in `RepoDecoderTests.swift`**
  - Test decoding a realistic Mihon/Keiyoushi `index.min.json` with multiple languages and `nsfw: 1`.
  - Test decoding an LNReader v3 `plugins.min.json` array entry and deriving resolved plugin URLs.
  - Test rejecting malformed JSON with a typed decode error.
- [ ] **Step 2: Implement `MangaRepoDecoder.swift` and `NovelRepoDecoder.swift`**
- [ ] **Step 3: Verify tests (when Swift available) and commit**
  - Commit: `git commit -m "feat(repo-decoder): decode Mihon/Tadami index.min.json and LNReader v3 plugins.min.json"`

---

### Task 5: `BokrdData` SQLite Persistence & Backup/Restore

**Files:**
- Create: `Sources/BokrdData/DatabaseManager.swift`
- Create: `Sources/BokrdData/Repositories.swift`
- Create: `Sources/BokrdData/BackupService.swift`
- Test: `Tests/BokrdDataTests/DataLayerTests.swift`

**Interfaces:**
- Consumes: `BokrdDomain`
- Produces:
  - `DatabaseManager` (GRDB `DatabaseQueue` wrapper with `inMemory()` for tests and `onDisk(url:)` for app; migrations `v1_initial`)
  - `LibraryRepository`: upsert/fetch/toggle favorite `MediaItem`, upsert/fetch/update `Chapter`, `Category` CRUD, `HistoryEntry` logging, recent reads & updates feed queries
  - `ExtensionRepository`: `ExtensionRepo` CRUD, `InstalledExtension` upsert (automatically resets `trusted = false` if `signatureSha256` changes on update!)
  - `BackupService`: `exportJSON() throws -> Data` and `importJSON(_ data: Data) throws`

- [ ] **Step 1: Write failing tests in `DataLayerTests.swift`**
  - CRUD round-trip for `MediaItem`, `Chapter`, `Category`, `HistoryEntry`, `ExtensionRepo`.
  - Signature-change trust reset test (Review Focus #2): updating an `InstalledExtension` with a new `signatureSha256` resets `trusted` to `false` while keeping `MediaItem` library entries and `HistoryEntry` intact.
  - Backup export/import round-trip test.
- [ ] **Step 2: Implement `DatabaseManager.swift`, `Repositories.swift`, and `BackupService.swift`**
- [ ] **Step 3: Commit**
  - Commit: `git commit -m "feat(data): add GRDB SQLite store, repositories, trust-reset on key change, and JSON backup"`

---

### Task 6: `BokrdDexVM` APK Reader, Binary AXML, DEX Parser & Bytecode Interpreter

**Files:**
- Create: `Sources/BokrdDexVM/ApkReader.swift`
- Create: `Sources/BokrdDexVM/BinaryXmlParser.swift`
- Create: `Sources/BokrdDexVM/DexFile.swift`
- Create: `Sources/BokrdDexVM/DexValue.swift`
- Create: `Sources/BokrdDexVM/NativeBridge.swift`
- Create: `Sources/BokrdDexVM/DexInterpreter.swift`
- Test: `Tests/BokrdDexVMTests/DexVMTests.swift`

**Interfaces:**
- Consumes: `BokrdExtensionAPI` (`ExtensionError`), `ZIPFoundation`
- Produces:
  - `ApkManifestMetadata` (`packageName`, `versionName`, `versionCode`, `extensionClass`, `isNsfw`, `signatureSha256`)
  - `ApkArchive` (`manifest`, `dexFiles: [DexFile]`, `hasNativeLibraries: Bool`, `nativeLibraryNames: [String]`)
  - `ApkReader.read(apkURL: URL) throws -> ApkArchive` (supports multi-dex `classes.dex`, `classes2.dex`, ...; rejects truncated/missing manifest with `ExtensionError.malformedPackage`)
  - `DexFile.parse(_ data: Data) throws -> DexFile`
  - `DexObject`, `DexValue` (`.void`, `.int(Int32)`, `.long(Int64)`, `.float(Float)`, `.double(Double)`, `.object(DexObject?)`), `DexClassInstance`
  - `protocol NativeClassBridge: AnyObject` (`invokeStatic`, `invokeVirtual`, `construct`)
  - `DexInterpreter` with `load(dexFiles:)`, `instantiate(className:)`, `invoke(target:methodName:descriptor:args:)`, and configurable `instructionBudget: Int` (default `500_000`)

- [ ] **Step 1: Write failing unit tests in `DexVMTests.swift`**
  - Hand-crafted valid minimal `.dex` binary fixture testing: arithmetic (`add-int`, `sub-int`, `mul-int`), branching (`if-eq`, `if-lt`, `goto`), `const-string`, `new-instance`, `invoke-direct`, `invoke-virtual`, `iget`/`iput`, `sget`/`sput`, try/catch throw handling.
  - Runaway loop `.dex` fixture verifying `DexInterpreter` throws `ExtensionError.executionLimitExceeded` (Review Focus #3).
  - Truncated/missing-manifest ZIP fixture verifying `ApkReader.read` throws `ExtensionError.malformedPackage` (Review Focus #1).
- [ ] **Step 2: Implement `ApkReader.swift`, `BinaryXmlParser.swift`, `DexFile.swift`, `DexValue.swift`, `NativeBridge.swift`, and `DexInterpreter.swift`**
  - Support full DEX header/string/type/proto/field/method/class_def/code_item parsing including ULEB128/SLEB128 decoders and try/catch handler lists.
  - Handle core Dalvik opcodes cleanly; throw `ExtensionError.unsupportedOpcode(opcode)` on unimplemented opcodes rather than crashing.
- [ ] **Step 3: Commit**
  - Commit: `git commit -m "feat(dex-vm): implement APK/AXML reader, multi-dex parser, and budgeted Dalvik interpreter"`

---

### Task 7: `BokrdAndroidShims` & `DexExtensionRuntime`

**Files:**
- Create: `Sources/BokrdAndroidShims/ShimRegistry.swift`
- Create: `Sources/BokrdAndroidShims/JavaLangShims.swift`
- Create: `Sources/BokrdAndroidShims/JavaUtilShims.swift`
- Create: `Sources/BokrdAndroidShims/JsonShims.swift`
- Create: `Sources/BokrdAndroidShims/OkHttpShims.swift`
- Create: `Sources/BokrdAndroidShims/JsoupShims.swift`
- Create: `Sources/BokrdAndroidShims/AndroidAndRxShims.swift`
- Create: `Sources/BokrdAndroidShims/TachiyomiSourceShims.swift`
- Create: `Sources/BokrdAndroidShims/DexExtensionRuntime.swift`
- Test: `Tests/BokrdAndroidShimsTests/AndroidShimsTests.swift`

**Interfaces:**
- Consumes: `BokrdDomain`, `BokrdExtensionAPI`, `BokrdDexVM`, `SwiftSoup`
- Produces:
  - `HttpTransport` protocol (`execute(request: HttpRequestData) async throws -> HttpResponseData`) with `URLSessionHttpTransport` default implementation detecting Cloudflare challenge markers (`cf-mitigated`, HTTP 403/503 + `"Just a moment..."` / `"cf-browser-verification"`) and throwing `ExtensionError.cloudflareRequired(url:sourceId:)`
  - `ShimRegistry` registering: `java.lang.*`, `java.util.*`, `java.net.URLEncoder`/`URLDecoder`, `kotlin.jvm.internal.Intrinsics`, `org.json.*`, `com.google.gson.*`, `okhttp3.*` (with `Interceptor` chain execution), `org.jsoup.*` (via `SwiftSoup`), `android.net.Uri`, `android.util.Base64`, `android.util.Log`, `android.content.SharedPreferences` (namespaced `UserDefaults`), `rx.Observable`/`Single` minimal sync shims, `kotlin.coroutines.Continuation` stub, `eu.kanade.tachiyomi.source.*` (`HttpSource`, `ParsedHttpSource`, `SourceFactory`, `SManga`, `SChapter`, `Page`, `MangasPage`, `FilterList`)
  - `DexExtensionRuntime: ExtensionRuntime` invoking `*Request` / `*Parse` directly on standard `HttpSource`/`ParsedHttpSource` subclasses (with `fetch*`/`get*` fallback)

- [ ] **Step 1: Write failing tests in `AndroidShimsTests.swift`**
  - Verify `OkHttp` + `Interceptor` chain modifies headers and executes through a mock `HttpTransport`.
  - Verify Cloudflare 403 challenge response throws `ExtensionError.cloudflareRequired` (Review Focus #4).
  - Verify `Jsoup.parse` selector queries (`select`, `selectFirst`, `text`, `attr`, `absUrl`) via `SwiftSoup`.
  - Verify `org.json.JSONObject` and `gson.JsonParser` tree extraction.
  - Verify `DexExtensionRuntime` computes deterministic `SourceID.manga(...)` for loaded sources.
- [ ] **Step 2: Implement all shim modules and `DexExtensionRuntime.swift`**
- [ ] **Step 3: Commit**
  - Commit: `git commit -m "feat(android-shims): add OkHttp, Jsoup, JSON, Android, Rx, and Tachiyomi source shims with DexExtensionRuntime"`

---

### Task 8: `BokrdNovelJS` LNReader v3 Plugin Host

**Files:**
- Create: `Sources/BokrdNovelJS/CheerioShim.swift`
- Create: `Sources/BokrdNovelJS/NovelJSBootstrap.swift`
- Create: `Sources/BokrdNovelJS/NovelJSRuntime.swift`
- Test: `Tests/BokrdRepoDecoderTests/NovelPluginContractTests.swift`

**Interfaces:**
- Consumes: `BokrdDomain`, `BokrdExtensionAPI`, `SwiftSoup`, `BokrdAndroidShims` (`HttpTransport` / Cloudflare detection)
- Produces:
  - `NovelJSRuntime: NovelPluginRuntime`
  - On Apple platforms (`#if canImport(JavaScriptCore)`): isolated `JSContext` with CommonJS `require()` shim supporting `@libs/fetch` (`fetchApi`, `fetchText`, `fetchProto`), `@libs/filterInputs`, `@libs/defaultCover`, `@libs/novelStatus`, and `cheerio` (backed by `SwiftSoup` via Swift bridge callback). Throws `ExtensionError.missingNativeModule(name)` on unknown `require()` imports (Review Focus #5).
  - Cloudflare challenge detection throwing `ExtensionError.cloudflareRequired(url:sourceId:)` (Review Focus #4).

- [ ] **Step 1: Implement `CheerioShim.swift` (SwiftSoup-backed HTML selector helpers callable from JS)**
- [ ] **Step 2: Implement `NovelJSBootstrap.swift` (CommonJS `require()`, `@libs/*` JS stubs, async `fetch` Promise bridge)**
- [ ] **Step 3: Implement `NovelJSRuntime.swift` conforming to `NovelPluginRuntime`**
- [ ] **Step 4: Write unit tests for `CheerioShim` selector behavior and unknown-module error handling**
- [ ] **Step 5: Commit**
  - Commit: `git commit -m "feat(novel-js): implement LNReader v3 JavaScriptCore host with CommonJS and cheerio shims"`

---

### Task 9: `BokrdAppUI` Aurora SwiftUI Interface & App Wiring

**Files:**
- Create: `Sources/BokrdAppUI/Theme/AuroraTheme.swift`
- Create: `Sources/BokrdAppUI/State/AppContainer.swift`
- Create: `Sources/BokrdAppUI/Components/MediaCoverCard.swift`
- Create: `Sources/BokrdAppUI/Components/CloudflareWebViewSheet.swift`
- Create: `Sources/BokrdAppUI/Screens/RootTabView.swift`
- Create: `Sources/BokrdAppUI/Screens/HomeView.swift`
- Create: `Sources/BokrdAppUI/Screens/LibraryView.swift`
- Create: `Sources/BokrdAppUI/Screens/UpdatesView.swift`
- Create: `Sources/BokrdAppUI/Screens/BrowseView.swift`
- Create: `Sources/BokrdAppUI/Screens/TitleCardView.swift`
- Create: `Sources/BokrdAppUI/Screens/MangaReaderView.swift`
- Create: `Sources/BokrdAppUI/Screens/NovelReaderView.swift`
- Create: `Sources/BokrdAppUI/Screens/MoreView.swift`
- Modify: `App/BokrdApp.swift`

**Interfaces:**
- Consumes: `BokrdDomain`, `BokrdData`, `BokrdExtensionAPI`, `BokrdRepoDecoder`, `BokrdAndroidShims`, `BokrdNovelJS`
- Produces: Complete 5-tab Aurora iOS app shell (`Home`, `Library`, `Updates`, `Browse`, `More`), pushed `TitleCardView`, full-screen `MangaReaderView` (vertical webtoon + paged LTR/RTL), `NovelReaderView` (Light/Sepia/Dark/AMOLED themes, typography controls), `CloudflareWebViewSheet`, extension trust prompt dialog, repo manager, history, downloads, categories, backup/restore, and Aurora appearance + Runtime Mode settings.

- [ ] **Step 1: Create `AuroraTheme.swift` and `AppContainer.swift` (ObservableObject / `@Observable` DI container wiring DB, repos, `DexExtensionRuntime`, `NovelJSRuntime`, `ArtJitRuntimeStub`, and `CloudflareWebViewSheet` retry state)**
- [ ] **Step 2: Create reusable `MediaCoverCard.swift` and `CloudflareWebViewSheet.swift`**
- [ ] **Step 3: Create 5 root tab screens (`RootTabView`, `HomeView`, `LibraryView`, `UpdatesView`, `BrowseView`, `MoreView`)**
  - `HomeView`: greeting header, hero continue-reading card, recently read carousel, Manga & Novel quick-jump sections respecting `AuroraPreferences`.
  - `LibraryView`: unified Manga + Novel grid/list with category chips, media type filter (`All` / `Manga` / `Novels`), unread badges, search & sort.
  - `UpdatesView`: chronological chapter updates grouped by day.
  - `BrowseView`: segmented `Manga Sources` / `Novel Sources` / `Extensions` / `Global Search`, with install + trust prompt and key-change warning.
  - `MoreView`: History, Downloads, Categories, Extension Repos (add/sync/delete), Backup/Restore, Settings (Aurora toggles, Reader defaults, Runtime Mode toggle between `Standard (No-JIT)` and `ART / Enhanced (Coming Soon)`).
- [ ] **Step 4: Create `TitleCardView.swift`, `MangaReaderView.swift`, and `NovelReaderView.swift`**
- [ ] **Step 5: Wire `App/BokrdApp.swift` to `AppContainer` and `RootTabView`**
- [ ] **Step 6: Commit**
  - Commit: `git commit -m "feat(ui): build Aurora SwiftUI interface, readers, WebView Cloudflare solver, and app wiring"`

---

## Self-Review

- **Spec coverage:** Every v1 goal (Aurora 5-tab UI, Title Card, Manga Reader, Novel Reader, `ExtensionRuntime` boundary with `ArtJitRuntimeStub`, headless DEX VM + Android/Tachiyomi/JSON/Rx/Interceptor shims, LNReader v3 `JavaScriptCore` host, Cloudflare `WKWebView` retry flow, deterministic `SourceID`, trust prompt + signing key-change reset, GRDB SQLite + backup/restore, zero bundled sources, SPM + XcodeGen + `macos-latest` CI) maps to an explicit task (Tasks 1–9).
- **Type consistency:** `ExtensionRuntime`, `NovelPluginRuntime`, `ExtensionError`, `SourceID`, `MediaItem`, `Chapter`, `AuroraPreferences`, `InstalledExtension`, `DexExtensionRuntime`, `NovelJSRuntime`, and `AppContainer` use consistent names across all tasks.
- **Review Focus:** All 5 uncovered/critical failure modes are explicitly named in Review Focus and pinned to owning tasks (Tasks 5, 6, 7, and 8).
