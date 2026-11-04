// swift-tools-version: 6.3

import PackageDescription

/// Swift → Kotlin bridge for cisum-android.
///
/// `BridgeCore` is plain Swift: each call takes strings and returns a JSON string.
/// `CisumBridge` is the JNI shell (`libCisumBridge.so`) the Kotlin app loads.
/// `cisum-probe` runs the same calls from `adb shell`, without the app.
let package = Package(
    name: "AndroidBridge",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CisumBridge", type: .dynamic, targets: ["CisumBridge"]),
        .executable(name: "cisum-probe", targets: ["cisum-probe"]),
    ],
    dependencies: [
        .package(path: "../YouTubeSDK"),
        .package(path: "../iTunesKit"),
        .package(path: "../LyricsKit"),
        .package(path: "../SpotifySDK"),
        .package(url: "https://github.com/swiftlang/swift-java-jni-core", from: "0.5.1"),
    ],
    targets: [
        .target(
            name: "BridgeCore",
            dependencies: [
                .product(name: "YouTubeSDK", package: "YouTubeSDK"),
                .product(name: "iTunesKit", package: "iTunesKit"),
                .product(name: "LyricsKit", package: "LyricsKit"),
                .product(name: "SpotifySDK", package: "SpotifySDK"),
            ],
            // Static FoundationNetworking pulls in libcurl, but SwiftPM's autolink list leaves out
            // curl's own deps, so --static-swift-stdlib links fail with undefined BIO_*/SSL_*.
            linkerSettings: ["ssl", "crypto", "z"].map { .linkedLibrary($0, .when(platforms: [.android])) }
        ),
        .target(
            name: "CisumBridge",
            dependencies: [
                "BridgeCore",
                .product(name: "SwiftJavaJNICore", package: "swift-java-jni-core"),
            ]
        ),
        .executableTarget(name: "cisum-probe", dependencies: ["BridgeCore"]),
    ]
)
