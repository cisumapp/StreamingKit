# cisum Swift SDKs on Android

`AndroidBridge` builds `libCisumBridge.so`. That library holds YouTubeSDK, iTunesKit, LyricsKit
and SpotifySDK, statically linked with the Swift stdlib and Foundation. The Kotlin app
(`cisum-android`, `aaravgupta.cisum.swift.SwiftBridge`) calls it over JNI.

## Setup (macOS host)

Follow https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html.

```bash
swiftly install 6.4.2 && swiftly use --global-default 6.4.2
swift sdk install https://download.swift.org/swift-6.4.2-release/android-sdk/swift-6.4.2-RELEASE/swift-6.4.2-RELEASE_android.artifactbundle.tar.gz \
  --checksum 4d6ad63ea74becd58e123ff58b1b48c3be5ec0db0dff0ea5abe37ac007dd3233
sdkmanager "ndk;30.0.16248370"
ANDROID_NDK_HOME=~/Library/Android/sdk/ndk/30.0.16248370 \
  bash ~/Library/org.swift.swiftpm/swift-sdks/swift-6.4.2-RELEASE_android.artifactbundle/swift-android/scripts/setup-android-sdk.sh
```

Build any one package:

```bash
swift build --swift-sdk swift-6.4.2-RELEASE_android --triple aarch64-unknown-linux-android28 --static-swift-stdlib
```

Build the bridge into the app: `./build-android.sh [app/src/main/jniLibs]`. It strips the library
and copies `libc++_shared.so` next to it.

## Checking it without the app

`cisum-probe` makes the same calls from `adb shell`:

```bash
adb push .build/out/Products/Debug-android-aarch64/cisum-probe $NDK_SYSROOT/aarch64-linux-android/libc++_shared.so /data/local/tmp/cisum/
adb shell 'cd /data/local/tmp/cisum && LD_LIBRARY_PATH=. ./cisum-probe youtube.search query="daft punk"'
```

Methods: `youtube.search query`, `youtube.resolve videoId [preferAudio]`, `itunes.search term`,
`itunes.lookup id`, `lyrics.best track artist [album] [duration]`, `spotify.search query`,
`spotify.canvas trackId | title [artist]`.

## The bridge

There is one JNI export, `SwiftBridge.nativeCall(method, argsJson): String`. It returns JSON, and
a Swift error reaches Kotlin as a `RuntimeException`. The Swift side blocks the calling thread
until the async SDK call finishes, so Kotlin runs it on `Dispatchers.IO`. Cancelling the Kotlin
coroutine does not cancel the Swift call.

I wrote the JNI by hand instead of using swift-java `jextract --mode jni`. The API is seven
string-in, JSON-out calls, and jextract would add a code generator, a Gradle plugin and a JDK
requirement for no gain at that size. Switch to jextract if the API grows typed models.

## Gotchas

- **Toolchain must match the SDK exactly.** Use swiftly's toolchain, not Xcode's `swift`. With
  6.3.2, manifests failed with `unknown argument: '-target-arch-variant'`, because the old
  OSS swiftc was reading Xcode 27's macOS SDK. 6.4.2 fixes that.
- **`--static-swift-stdlib` link fails** with undefined `BIO_*`/`SSL_*`. SwiftPM leaves libcurl's
  dependencies out of the autolink list. `BridgeCore` links `ssl`, `crypto` and `z` on Android.
  `--build-system native` fails in a different way (`unable to find library -l_CFURLSessionInterface`).
- **`URLSession` lives in `FoundationNetworking`, and `XMLParser` lives in `FoundationXML`**
  off Apple platforms. Each SDK now imports them under `#if canImport(...)`.
- **CryptoKit:** SpotifySDKCore uses swift-crypto's `Crypto` on Android and Linux only.
- **Don't hop to the main actor.** Nothing drains the Swift main queue on Android, because
  there is no Looper integration. `YouTube.shared` is `@MainActor`, and calling it from a JNI
  thread hangs forever. The bridge uses the `YouTubeMusicClient` and `YouTubeStreamResolver`
  actors directly.
- **JNI "UTF" means modified UTF-8.** `NewStringUTF` and `GetStringUTFChars` mangle emoji. The
  bridge uses the UTF-16 `NewString` and `GetStringChars` instead.
- **There's no JavaScriptCore**, so YouTubeSDK's JS n/sig solver and ProviderSDK's JS plugin
  runtime are compiled out. Resolve still returns HLS through the clients that need no solving.
  ProviderSDK is not ported.
- **`Bundle.module`:** an APK has no `*_*.bundle` directory next to the `.so`. That is fine
  today, because the only `Bundle.module` reads sit on the JavaScriptCore path, but any new
  resource read would crash on Android.
- **SpotifyOAuth** (WebView login, SwiftUI and Combine) and the `SpotifySDK` facade are
  `#if canImport(WebKit)`. Android uses `SpotifyAuthService.headless()`, an anonymous
  web-player token.
- **Canvas comes back `null` for anonymous tokens.** Pathfinder answers `"canvas": null`, and
  macOS does the same, so it is not caused by the port.
- **Size:** the stripped `libCisumBridge.so` is about 62 MB, mostly ICU data from
  FoundationInternationalization.
