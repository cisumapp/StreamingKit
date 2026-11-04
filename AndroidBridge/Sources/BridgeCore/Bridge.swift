import Foundation
import YouTubeSDK
import iTunesKit
import LyricsKit
import SpotifySDK

/// One entry point for every bridged call: a method name, string arguments, a JSON reply.
///
/// ponytail: one string-keyed dispatch instead of one JNI export per call. Adding a call is
/// one `case` here plus one Kotlin wrapper. Move to swift-java jextract if the API grows typed.
public enum Bridge {
    public struct Failure: Error, CustomStringConvertible {
        public let description: String
        init(_ d: String) { description = d }
    }

    // Not `YouTube.shared`: that facade is @MainActor, and on Android nothing drains the main
    // queue (no Looper integration), so any main-actor hop from a JNI thread hangs forever.
    static let music = YouTubeMusicClient()
    static let spotify = SpotifyPathfinderClient(auth: .headless())

    public static func call(_ method: String, _ args: [String: String]) async throws -> String {
        func arg(_ k: String) throws -> String {
            guard let v = args[k], !v.isEmpty else { throw Failure("\(method): missing '\(k)'") }
            return v
        }

        switch method {
        case "youtube.search":
            return try encode(try await music.search(try arg("query")))

        case "youtube.resolve":
            let info = try await YouTubeStreamResolver.shared.resolve(
                videoId: try arg("videoId"), preferAudio: args["preferAudio"] == "true")
            return try json([
                "videoId": info.video.id,
                "title": info.video.title,
                "channel": info.video.channelTitle,
                "duration": info.video.duration ?? 0,
                "url": info.preferredStreamURL?.absoluteString ?? NSNull(),
                "hls": info.hlsURL?.absoluteString ?? NSNull(),
                "formats": info.formats.count,
            ])

        case "youtube.solveN":
            // Throttle-token solve; on Android this runs in SwiftJS's WebView.
            let solved = await YouTubeJSResolver.shared.solveN(playerID: try arg("playerID"), n: try arg("n"))
            return try json(["n": args["n"]!, "solved": solved as Any? ?? NSNull()] as [String: Any])

        case "itunes.search":
            return try encode(try await iTunesKit().searchSongs(term: try arg("term")))

        case "itunes.lookup":
            return try encode(try await SearchService().lookup(id: try arg("id")))

        case "lyrics.best":
            let record = try await LyricsKit.shared.bestLyrics(
                trackName: try arg("track"), artistName: try arg("artist"),
                albumName: args["album"] ?? "", durationInSeconds: Int(args["duration"] ?? "") ?? 0)
            return record.map { try? encode($0) }.flatMap { $0 } ?? "null"

        case "spotify.search":
            return try encode(try await SpotifySearchClient(pathfinder: spotify).search(try arg("query")))

        case "spotify.canvas":
            // By id, or by "title artist" — the way the app looks Canvas up for any song.
            var trackID = args["trackId"] ?? ""
            if trackID.isEmpty {
                let hits = try await SpotifySearchClient(pathfinder: spotify)
                    .search("\(try arg("title")) \(args["artist"] ?? "")", limit: 1)
                guard let id = hits.tracks?.items.first?.id else { return #"{"url":null}"# }
                trackID = id
            }
            let url = try await spotify.canvasURL(trackID: trackID)
            return try json(["trackId": trackID, "url": url?.absoluteString ?? NSNull()])

        default:
            throw Failure("unknown method '\(method)'")
        }
    }

    /// Blocking form for JNI threads. Kotlin calls it off the main thread.
    public static func callBlocking(_ method: String, _ args: [String: String]) -> Result<String, Error> {
        final class Box: @unchecked Sendable { var result: Result<String, Error> = .failure(Failure("no result")) }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        Task {
            do { box.result = .success(try await call(method, args)) } catch { box.result = .failure(error) }
            done.signal()
        }
        done.wait()
        return box.result
    }

    static func encode<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    static func json(_ object: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
    }
}
