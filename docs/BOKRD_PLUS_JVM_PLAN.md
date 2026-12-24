# Bokrd Lite vs. Bokrd+ (Dual-Build Architecture)

Bokrd ships in two flavors from the same repository so users can choose between a tiny, fast-building app and full JVM extension compatibility:

| Flavor | Target / IPA | Runtime | Repo Extension Format | Approx. Size |
| --- | --- | --- | --- | --- |
| **Bokrd Lite** | `Bokrd-Lite-vX.Y.Z-unsigned.ipa` | Pure-Swift `BokrdDexVM` interpreter | `.apk` (DEX) + `.js` (LNReader) | Small (~a few MB) |
| **Bokrd+** | `BokrdPlus-vX.Y.Z-unsigned.ipa` | Embedded OpenJDK Mobile Zero (no JIT required) | `.jar` (real JVM bytecode) + `.js` + `.apk` fallback | Large (~100–200 MB) |

## How Bokrd+ Works (No JIT Required on iOS)
Because iOS disallows writable+executable memory pages without JIT, OpenJDK Mobile uses the **Zero C++ interpreter** (`ios-aarch64-zero-release`, static libs image) — the same approach used by Kototoro on iOS.

1. **Prebuilt Runtime (one-shot CI):**
   `.github/workflows/build-jvm-runtime.yml` compiles OpenJDK Mobile Zero for `aarch64-macos-ios` once and publishes `openjdk-mobile-ios-arm64-zero.tar.gz` as a GitHub Release asset (`jvm-runtime-v1`).
   - Normal **Bokrd+** builds download this prebuilt tarball in seconds rather than recompiling OpenJDK every push.
2. **Host Runner JAR (`jvm-host/`):**
   A small Java/Kotlin host JAR loaded by `JNI_CreateJavaVM` containing:
   - `app.bokrd.jvmhost.BokrdHostBridge` (JSON-based dispatch invoked from Swift via JNI)
   - `URLClassLoader` isolation per installed extension `.jar`
   - Real JVM dependencies (`okhttp3`, `jsoup`, `kotlinx.serialization`, `kotlinx.coroutines`, Tachiyomi `source-api` compat)
3. **Swift Bridge (`Sources/BokrdJvmHost/`):**
   Implements `ExtensionRuntime` + `novelChapterText` behind `#if BOKRD_PLUS_JVM` so **Bokrd Lite** has zero OpenJDK/JNI dependency.
4. **Repo Support:**
   `ProtoStoreDecoder.swift` already parses `resources.jarUrl` from `index.pb` / `index.json` repos (such as NovelSourcery/extensions, where every extension ships a compiled `.jar` right alongside its `.apk`).

## Licensing Note
OpenJDK Mobile is GPLv2 with the **Classpath Exception**. Keep **Bokrd+** in its own build target/workflow so **Bokrd Lite** remains completely free of any JVM binaries.
