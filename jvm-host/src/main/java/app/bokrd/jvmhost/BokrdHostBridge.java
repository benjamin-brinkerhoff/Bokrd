package app.bokrd.jvmhost;

import eu.kanade.tachiyomi.source.model.FilterList;
import eu.kanade.tachiyomi.source.model.MangasPage;
import eu.kanade.tachiyomi.source.model.Page;
import eu.kanade.tachiyomi.source.model.SChapter;
import eu.kanade.tachiyomi.source.model.SManga;
import eu.kanade.tachiyomi.source.model.SMangaUpdate;
import kotlin.Result;
import kotlin.coroutines.Continuation;
import kotlin.coroutines.CoroutineContext;
import kotlin.coroutines.EmptyCoroutineContext;
import kotlin.coroutines.intrinsics.IntrinsicsKt;

import java.io.File;
import java.lang.reflect.Constructor;
import java.lang.reflect.Method;
import java.net.URL;
import java.net.URLClassLoader;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;

/**
 * Entry point invoked from Swift (BokrdJvmHost) over JNI inside Bokrd+.
 *
 * Isolates each installed third-party extension JAR in its own URLClassLoader
 * while sharing the bundled JVM runtime libraries (OkHttp 5, Okio, Jsoup,
 * Kotlin stdlib, kotlinx.coroutines, kotlinx.serialization) and Bokrd's
 * minimal pure-Java Android/Mihon compat layer from the parent classloader.
 */
public final class BokrdHostBridge {
    private static final Map<String, URLClassLoader> LOADERS = new ConcurrentHashMap<>();
    private static final Map<String, List<Long>> PACKAGE_SOURCES = new ConcurrentHashMap<>();
    private static final Map<Long, SourceRecord> SOURCES = new ConcurrentHashMap<>();

    private static final class SourceRecord {
        final long id;
        final String packageKey;
        final String name;
        final String lang;
        final String baseUrl;
        final boolean supportsLatest;
        final String className;
        final Object instance;

        SourceRecord(long id, String packageKey, String name, String lang, String baseUrl,
                     boolean supportsLatest, String className, Object instance) {
            this.id = id;
            this.packageKey = packageKey;
            this.name = name;
            this.lang = lang;
            this.baseUrl = baseUrl;
            this.supportsLatest = supportsLatest;
            this.className = className;
            this.instance = instance;
        }
    }

    static {
        try {
            uy.kohesive.injekt.api.InjektScope scope = uy.kohesive.injekt.InjektKt.getInjekt();
            scope.registerSingleton(android.app.Application.class, new android.app.Application());
            scope.registerSingleton(eu.kanade.tachiyomi.network.NetworkHelper.class, new eu.kanade.tachiyomi.network.NetworkHelper());
            kotlinx.serialization.json.Json json = kotlinx.serialization.json.JsonKt.Json(
                kotlinx.serialization.json.Json.Default,
                builder -> {
                    builder.setIgnoreUnknownKeys(true);
                    builder.setLenient(true);
                    builder.setExplicitNulls(false);
                    return kotlin.Unit.INSTANCE;
                }
            );
            scope.registerSingleton(kotlinx.serialization.json.Json.class, json);
        } catch (Throwable t) {
            System.err.println("BokrdHostBridge init warning: " + t);
        }
    }

    private BokrdHostBridge() {}

    public static String loadExtensionJar(String packageKey, String jarPath) {
        try {
            File file = new File(jarPath);
            if (!file.exists()) {
                return jsonError("JAR file not found: " + jarPath);
            }
            unloadInternal(packageKey);

            URL[] urls = new URL[] { file.toURI().toURL() };
            URLClassLoader loader = new URLClassLoader(urls, BokrdHostBridge.class.getClassLoader());
            LOADERS.put(packageKey, loader);

            List<SourceRecord> discovered = new ArrayList<>();
            List<String> classNames = collectClassNames(file);
            List<String> warnings = new ArrayList<>();

            for (String className : classNames) {
                try {
                    Class<?> cls = Class.forName(className, false, loader);
                    if (cls.isInterface() || cls.isEnum() || cls.isAnnotation()) continue;
                    if (java.lang.reflect.Modifier.isAbstract(cls.getModifiers())) continue;

                    boolean isFactory = implementsOrExtends(cls, "eu.kanade.tachiyomi.source.SourceFactory");
                    boolean isSource = implementsOrExtends(cls, "eu.kanade.tachiyomi.source.Source")
                        || implementsOrExtends(cls, "eu.kanade.tachiyomi.source.online.HttpSource")
                        || implementsOrExtends(cls, "eu.kanade.tachiyomi.source.CatalogueSource");

                    if (!isFactory && !isSource) continue;

                    Constructor<?> ctor;
                    try {
                        ctor = cls.getDeclaredConstructor();
                    } catch (NoSuchMethodException ignored) {
                        continue;
                    }
                    ctor.setAccessible(true);
                    Object obj = ctor.newInstance();

                    if (isFactory) {
                        Method createSources = obj.getClass().getMethod("createSources");
                        Object listObj = createSources.invoke(obj);
                        if (listObj instanceof Iterable<?>) {
                            for (Object src : (Iterable<?>) listObj) {
                                if (src != null) {
                                    discovered.add(describeSource(packageKey, src));
                                }
                            }
                        }
                    } else {
                        discovered.add(describeSource(packageKey, obj));
                    }
                } catch (Throwable t) {
                    if (warnings.size() < 5) {
                        Throwable root = rootCause(t);
                        warnings.add(className + ": " + root.getClass().getSimpleName()
                            + (root.getMessage() != null ? " (" + root.getMessage() + ")" : ""));
                    }
                }
            }

            List<Long> ids = new ArrayList<>();
            StringBuilder sourcesJson = new StringBuilder("[");
            for (int i = 0; i < discovered.size(); i++) {
                SourceRecord rec = discovered.get(i);
                SOURCES.put(rec.id, rec);
                ids.add(rec.id);
                if (i > 0) sourcesJson.append(',');
                sourcesJson.append("{\"id\":").append(rec.id)
                    .append(",\"name\":\"").append(escape(rec.name)).append('"')
                    .append(",\"lang\":\"").append(escape(rec.lang)).append('"')
                    .append(",\"baseUrl\":\"").append(escape(rec.baseUrl)).append('"')
                    .append(",\"supportsLatest\":").append(rec.supportsLatest)
                    .append(",\"className\":\"").append(escape(rec.className)).append("\"}");
            }
            sourcesJson.append(']');
            PACKAGE_SOURCES.put(packageKey, ids);

            StringBuilder warnJson = new StringBuilder("[");
            for (int i = 0; i < warnings.size(); i++) {
                if (i > 0) warnJson.append(',');
                warnJson.append('"').append(escape(warnings.get(i))).append('"');
            }
            warnJson.append(']');

            return "{\"ok\":true"
                + ",\"package\":\"" + escape(packageKey) + "\""
                + ",\"jar\":\"" + escape(file.getName()) + "\""
                + ",\"scannedClasses\":" + classNames.size()
                + ",\"sources\":" + sourcesJson
                + ",\"warnings\":" + warnJson
                + "}";
        } catch (Throwable t) {
            Throwable root = rootCause(t);
            return jsonError(root.getClass().getSimpleName() + ": " + root.getMessage());
        }
    }

    public static String dispatch(String action, String payloadJson) {
        if (action == null) return jsonError("Missing action");
        try {
            switch (action) {
                case "runtimeInfo":
                    return runtimeInfo();
                case "listLoaded":
                    return listLoaded();
                case "unloadJar":
                    return unloadJar(payloadJson);
                case "popular":
                    return runPopular(payloadJson);
                case "latest":
                    return runLatest(payloadJson);
                case "search":
                    return runSearch(payloadJson);
                case "details":
                    return runDetails(payloadJson);
                case "chapters":
                    return runChapters(payloadJson);
                case "pages":
                    return runPages(payloadJson);
                case "pageText":
                    return runPageText(payloadJson);
                default:
                    return jsonError("Unknown JVM host action: " + action);
            }
        } catch (Throwable t) {
            Throwable root = rootCause(t);
            return jsonError(root.getClass().getSimpleName() + ": " + root.getMessage());
        }
    }

    private static SourceRecord requireSource(String payloadJson) {
        Long sourceId = extractLongField(payloadJson, "sourceId");
        SourceRecord rec = sourceId != null ? SOURCES.get(sourceId) : null;
        if (rec == null) {
            throw new IllegalStateException("Source " + sourceId + " is not loaded in Bokrd+ JVM (" + SOURCES.size() + " loaded).");
        }
        return rec;
    }

    private static String runPopular(String payloadJson) throws Exception {
        SourceRecord rec = requireSource(payloadJson);
        int page = (int) extractLongOrDefault(payloadJson, "page", 1L);
        Method m = rec.instance.getClass().getMethod("getPopularManga", int.class, Continuation.class);
        Object res = awaitSuspend(m, rec.instance, page);
        return encodeMangasPage(res);
    }

    private static String runLatest(String payloadJson) throws Exception {
        SourceRecord rec = requireSource(payloadJson);
        int page = (int) extractLongOrDefault(payloadJson, "page", 1L);
        Method m = rec.instance.getClass().getMethod("getLatestUpdates", int.class, Continuation.class);
        Object res = awaitSuspend(m, rec.instance, page);
        return encodeMangasPage(res);
    }

    private static String runSearch(String payloadJson) throws Exception {
        SourceRecord rec = requireSource(payloadJson);
        int page = (int) extractLongOrDefault(payloadJson, "page", 1L);
        String query = extractStringOrDefault(payloadJson, "query", "");
        FilterList filters = new FilterList();
        try {
            Method getFilters = rec.instance.getClass().getMethod("getFilterList");
            Object f = getFilters.invoke(rec.instance);
            if (f instanceof FilterList) filters = (FilterList) f;
        } catch (Throwable ignored) {}
        Method m = rec.instance.getClass().getMethod("getSearchManga", int.class, String.class, FilterList.class, Continuation.class);
        Object res = awaitSuspend(m, rec.instance, page, query, filters);
        return encodeMangasPage(res);
    }

    private static String runDetails(String payloadJson) throws Exception {
        SourceRecord rec = requireSource(payloadJson);
        SManga manga = buildSManga(payloadJson);
        Method m = rec.instance.getClass().getMethod("getMangaUpdate", SManga.class, List.class, boolean.class, boolean.class, Continuation.class);
        Object res = awaitSuspend(m, rec.instance, manga, Collections.emptyList(), true, false);
        if (res instanceof SMangaUpdate) {
            SManga updated = ((SMangaUpdate) res).getManga();
            if (updated != null) manga = updated;
        } else if (res instanceof SManga) {
            manga = (SManga) res;
        }
        return "{\"ok\":true,\"item\":" + encodeSManga(manga) + "}";
    }

    private static String runChapters(String payloadJson) throws Exception {
        SourceRecord rec = requireSource(payloadJson);
        SManga manga = buildSManga(payloadJson);
        Method m = rec.instance.getClass().getMethod("getMangaUpdate", SManga.class, List.class, boolean.class, boolean.class, Continuation.class);
        Object res = awaitSuspend(m, rec.instance, manga, Collections.emptyList(), false, true);
        List<SChapter> chapters = Collections.emptyList();
        if (res instanceof SMangaUpdate) {
            chapters = ((SMangaUpdate) res).getChapters();
        } else if (res instanceof List<?>) {
            List<SChapter> tmp = new ArrayList<>();
            for (Object o : (List<?>) res) {
                if (o instanceof SChapter) tmp.add((SChapter) o);
            }
            chapters = tmp;
        }
        StringBuilder sb = new StringBuilder("{\"ok\":true,\"chapters\":[");
        for (int i = 0; i < chapters.size(); i++) {
            SChapter ch = chapters.get(i);
            if (i > 0) sb.append(',');
            sb.append("{\"url\":\"").append(escape(nonNull(ch.getUrl()))).append('"')
                .append(",\"name\":\"").append(escape(nonNull(ch.getName()))).append('"')
                .append(",\"chapterNumber\":").append(ch.getChapter_number())
                .append(",\"dateUpload\":").append(ch.getDate_upload())
                .append(",\"scanlator\":\"").append(escape(nonNull(ch.getScanlator()))).append("\"}");
        }
        sb.append("]}");
        return sb.toString();
    }

    private static String runPages(String payloadJson) throws Exception {
        SourceRecord rec = requireSource(payloadJson);
        SChapter ch = SChapter.Companion.create();
        ch.setUrl(extractStringOrDefault(payloadJson, "url", ""));
        ch.setName(extractStringOrDefault(payloadJson, "name", ""));
        Method m = rec.instance.getClass().getMethod("getPageList", SChapter.class, Continuation.class);
        Object res = awaitSuspend(m, rec.instance, ch);
        StringBuilder sb = new StringBuilder("{\"ok\":true,\"pages\":[");
        if (res instanceof List<?>) {
            List<?> list = (List<?>) res;
            for (int i = 0; i < list.size(); i++) {
                Object o = list.get(i);
                if (!(o instanceof Page)) continue;
                Page p = (Page) o;
                if (i > 0) sb.append(',');
                sb.append("{\"index\":").append(p.getIndex())
                    .append(",\"url\":\"").append(escape(nonNull(p.getUrl()))).append('"')
                    .append(",\"imageUrl\":\"").append(escape(nonNull(p.getImageUrl()))).append("\"}");
            }
        }
        sb.append("]}");
        return sb.toString();
    }

    private static String runPageText(String payloadJson) throws Exception {
        SourceRecord rec = requireSource(payloadJson);
        String chapterUrl = extractStringOrDefault(payloadJson, "url", "");
        SChapter ch = SChapter.Companion.create();
        ch.setUrl(chapterUrl);
        ch.setName(extractStringOrDefault(payloadJson, "name", ""));

        Page targetPage = new Page(0, chapterUrl, null, null);
        try {
            Method pageListMethod = rec.instance.getClass().getMethod("getPageList", SChapter.class, Continuation.class);
            Object listObj = awaitSuspend(pageListMethod, rec.instance, ch);
            if (listObj instanceof List<?> && !((List<?>) listObj).isEmpty()) {
                Object first = ((List<?>) listObj).get(0);
                if (first instanceof Page) targetPage = (Page) first;
            }
        } catch (Throwable ignored) {}

        Method fetchText = rec.instance.getClass().getMethod("fetchPageText", Page.class, Continuation.class);
        Object textObj = awaitSuspend(fetchText, rec.instance, targetPage);
        String text = textObj == null ? "" : textObj.toString();
        return "{\"ok\":true,\"text\":\"" + escape(text) + "\"}";
    }

    private static SManga buildSManga(String payloadJson) {
        SManga manga = SManga.Companion.create();
        manga.setUrl(extractStringOrDefault(payloadJson, "url", ""));
        manga.setTitle(extractStringOrDefault(payloadJson, "title", ""));
        return manga;
    }

    private static String encodeMangasPage(Object res) {
        if (!(res instanceof MangasPage)) {
            return jsonError("Expected MangasPage, got " + (res == null ? "null" : res.getClass().getName()));
        }
        MangasPage page = (MangasPage) res;
        List<SManga> items = page.getMangas();
        StringBuilder sb = new StringBuilder("{\"ok\":true,\"hasNextPage\":").append(page.getHasNextPage()).append(",\"items\":[");
        for (int i = 0; i < items.size(); i++) {
            if (i > 0) sb.append(',');
            sb.append(encodeSManga(items.get(i)));
        }
        sb.append("]}");
        return sb.toString();
    }

    private static String encodeSManga(SManga m) {
        return "{\"url\":\"" + escape(nonNull(m.getUrl())) + "\""
            + ",\"title\":\"" + escape(nonNull(m.getTitle())) + "\""
            + ",\"thumbnailUrl\":\"" + escape(nonNull(m.getThumbnail_url())) + "\""
            + ",\"author\":\"" + escape(nonNull(m.getAuthor())) + "\""
            + ",\"artist\":\"" + escape(nonNull(m.getArtist())) + "\""
            + ",\"description\":\"" + escape(nonNull(m.getDescription())) + "\""
            + ",\"genre\":\"" + escape(nonNull(m.getGenre())) + "\""
            + ",\"status\":" + m.getStatus()
            + "}";
    }

    private static Object awaitSuspend(Method method, Object target, Object... args) throws Exception {
        CompletableFuture<Object> future = new CompletableFuture<>();
        Continuation<Object> continuation = new Continuation<Object>() {
            @Override
            public CoroutineContext getContext() {
                return EmptyCoroutineContext.INSTANCE;
            }

            @Override
            public void resumeWith(Object result) {
                if (result instanceof Result.Failure) {
                    future.completeExceptionally(((Result.Failure) result).exception);
                } else {
                    future.complete(result);
                }
            }
        };
        Object[] fullArgs = new Object[args.length + 1];
        System.arraycopy(args, 0, fullArgs, 0, args.length);
        fullArgs[args.length] = continuation;
        Object immediate = method.invoke(target, fullArgs);
        if (immediate != IntrinsicsKt.getCOROUTINE_SUSPENDED()) {
            return immediate;
        }
        return future.get(60, TimeUnit.SECONDS);
    }

    public static String runtimeInfo() {
        String ver = System.getProperty("java.version", "unknown");
        String vm = System.getProperty("java.vm.name", "OpenJDK Zero");
        boolean hasOkHttp = hasClass("okhttp3.OkHttpClient");
        boolean hasOkio = hasClass("okio.Buffer");
        boolean hasJsoup = hasClass("org.jsoup.Jsoup");
        boolean hasKotlin = hasClass("kotlin.Unit");
        boolean hasCoroutines = hasClass("kotlinx.coroutines.BuildersKt");
        boolean hasSerialization = hasClass("kotlinx.serialization.json.Json");
        boolean hasSourceApi = hasClass("eu.kanade.tachiyomi.source.online.HttpSource");
        return "{\"ok\":true"
            + ",\"javaVersion\":\"" + escape(ver) + "\""
            + ",\"vmName\":\"" + escape(vm) + "\""
            + ",\"loadedJars\":" + LOADERS.size()
            + ",\"loadedSources\":" + SOURCES.size()
            + ",\"libs\":{"
            + "\"kotlin\":" + hasKotlin
            + ",\"coroutines\":" + hasCoroutines
            + ",\"serialization\":" + hasSerialization
            + ",\"okhttp\":" + hasOkHttp
            + ",\"okio\":" + hasOkio
            + ",\"jsoup\":" + hasJsoup
            + ",\"sourceApi\":" + hasSourceApi
            + "}}";
    }

    private static List<String> collectClassNames(File jarFile) throws Exception {
        List<String> names = new ArrayList<>();
        try (JarFile jar = new JarFile(jarFile)) {
            Enumeration<JarEntry> entries = jar.entries();
            while (entries.hasMoreElements()) {
                JarEntry entry = entries.nextElement();
                String entryName = entry.getName();
                if (!entryName.endsWith(".class")) continue;
                if (entryName.startsWith("META-INF/")) continue;
                if (entryName.equals("module-info.class")) continue;
                names.add(entryName.substring(0, entryName.length() - 6).replace('/', '.'));
            }
        }
        return names;
    }

    private static boolean implementsOrExtends(Class<?> cls, String targetName) {
        Class<?> current = cls;
        while (current != null) {
            if (current.getName().equals(targetName)) return true;
            for (Class<?> iface : current.getInterfaces()) {
                if (implementsOrExtends(iface, targetName)) return true;
            }
            current = current.getSuperclass();
        }
        return false;
    }

    private static SourceRecord describeSource(String packageKey, Object instance) {
        long id = invokeLong(instance, "getId", packageKey.hashCode());
        String name = invokeString(instance, "getName", packageKey);
        String lang = invokeString(instance, "getLang", "all");
        String baseUrl = invokeString(instance, "getBaseUrl", "");
        boolean supportsLatest = invokeBoolean(instance, "getSupportsLatest", false);
        return new SourceRecord(id, packageKey, name, lang, baseUrl, supportsLatest, instance.getClass().getName(), instance);
    }

    private static long invokeLong(Object target, String method, long fallback) {
        try {
            Object v = target.getClass().getMethod(method).invoke(target);
            return (v instanceof Number) ? ((Number) v).longValue() : fallback;
        } catch (Throwable ignored) {
            return fallback;
        }
    }

    private static String invokeString(Object target, String method, String fallback) {
        try {
            Object v = target.getClass().getMethod(method).invoke(target);
            return v != null ? v.toString() : fallback;
        } catch (Throwable ignored) {
            return fallback;
        }
    }

    private static boolean invokeBoolean(Object target, String method, boolean fallback) {
        try {
            Object v = target.getClass().getMethod(method).invoke(target);
            return (v instanceof Boolean) ? (Boolean) v : fallback;
        } catch (Throwable ignored) {
            return fallback;
        }
    }

    private static Long extractLongField(String json, String key) {
        if (json == null || key == null) return null;
        String needle = "\"" + key + "\":";
        int idx = json.indexOf(needle);
        if (idx < 0) return null;
        int start = idx + needle.length();
        while (start < json.length() && Character.isWhitespace(json.charAt(start))) start++;
        int end = start;
        if (end < json.length() && json.charAt(end) == '-') end++;
        while (end < json.length() && Character.isDigit(json.charAt(end))) end++;
        if (end == start) return null;
        try {
            return Long.parseLong(json.substring(start, end));
        } catch (NumberFormatException ignored) {
            return null;
        }
    }

    private static long extractLongOrDefault(String json, String key, long def) {
        Long v = extractLongField(json, key);
        return v != null ? v : def;
    }

    private static String extractStringOrDefault(String json, String key, String def) {
        if (json == null || key == null) return def;
        String needle = "\"" + key + "\":";
        int idx = json.indexOf(needle);
        if (idx < 0) return def;
        int start = idx + needle.length();
        while (start < json.length() && Character.isWhitespace(json.charAt(start))) start++;
        if (start >= json.length() || json.charAt(start) != '"') return def;
        start++;
        StringBuilder sb = new StringBuilder();
        for (int i = start; i < json.length(); i++) {
            char c = json.charAt(i);
            if (c == '\\' && i + 1 < json.length()) {
                char next = json.charAt(++i);
                switch (next) {
                    case 'n': sb.append('\n'); break;
                    case 'r': sb.append('\r'); break;
                    case 't': sb.append('\t'); break;
                    case '"': sb.append('"'); break;
                    case '\\': sb.append('\\'); break;
                    case 'u':
                        if (i + 4 < json.length()) {
                            String hex = json.substring(i + 1, i + 5);
                            try {
                                sb.append((char) Integer.parseInt(hex, 16));
                                i += 4;
                            } catch (NumberFormatException ignored) {
                                sb.append('u');
                            }
                        }
                        break;
                    default: sb.append(next); break;
                }
            } else if (c == '"') {
                return sb.toString();
            } else {
                sb.append(c);
            }
        }
        return sb.toString();
    }

    private static Throwable rootCause(Throwable t) {
        Throwable curr = t;
        while (curr.getCause() != null && (curr instanceof java.lang.reflect.InvocationTargetException
                || curr instanceof java.util.concurrent.ExecutionException
                || curr instanceof ExceptionInInitializerError)) {
            curr = curr.getCause();
        }
        return curr;
    }

    private static String listLoaded() {
        Set<String> keys = new TreeSet<>(LOADERS.keySet());
        StringBuilder sb = new StringBuilder("{\"ok\":true,\"packages\":[");
        boolean first = true;
        for (String k : keys) {
            if (!first) sb.append(',');
            first = false;
            sb.append('"').append(escape(k)).append('"');
        }
        sb.append("],\"sourceCount\":").append(SOURCES.size()).append('}');
        return sb.toString();
    }

    private static void unloadInternal(String packageKey) {
        List<Long> oldIds = PACKAGE_SOURCES.remove(packageKey);
        if (oldIds != null) {
            for (Long id : oldIds) SOURCES.remove(id);
        }
        URLClassLoader previous = LOADERS.remove(packageKey);
        if (previous != null) {
            try { previous.close(); } catch (Exception ignored) {}
        }
    }

    private static String unloadJar(String packageKey) {
        if (packageKey == null || packageKey.isEmpty()) return jsonError("Missing packageKey");
        boolean existed = LOADERS.containsKey(packageKey);
        unloadInternal(packageKey);
        return "{\"ok\":true,\"removed\":" + existed + "}";
    }

    private static boolean hasClass(String name) {
        try {
            Class.forName(name, false, BokrdHostBridge.class.getClassLoader());
            return true;
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static String nonNull(String s) { return s == null ? "" : s; }

    private static String jsonError(String message) {
        return "{\"ok\":false,\"error\":\"" + escape(message == null ? "unknown error" : message) + "\"}";
    }

    private static String escape(String s) {
        StringBuilder sb = new StringBuilder(s.length() + 16);
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '\\': sb.append("\\\\"); break;
                case '"': sb.append("\\\""); break;
                case '\n': sb.append("\\n"); break;
                case '\r': sb.append("\\r"); break;
                case '\t': sb.append("\\t"); break;
                default:
                    if (c < 0x20) {
                        sb.append(String.format("\\u%04x", (int) c));
                    } else {
                        sb.append(c);
                    }
                    break;
            }
        }
        return sb.toString();
    }
}
