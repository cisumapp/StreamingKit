#if os(Android)
import BridgeCore
import Foundation
import SwiftJavaJNICore

/// Kotlin: `aaravgupta.cisum.swift.SwiftBridge.nativeCall(method: String, argsJson: String): String`
/// Returns the JSON reply, or throws `java.lang.RuntimeException` with the Swift error text.
@_cdecl("Java_aaravgupta_cisum_swift_SwiftBridge_nativeCall")
public func nativeCall(
    _ env: UnsafeMutablePointer<JNIEnv?>,
    _ this: jobject?,
    _ method: jstring?,
    _ argsJson: jstring?
) -> jstring? {
    let jni = env.pointee!.pointee
    func string(_ s: jstring?) -> String {
        // UTF-16, not GetStringUTFChars: JNI's "UTF" is modified UTF-8 and mangles emoji.
        guard let s, let chars = jni.GetStringChars(env, s, nil) else { return "" }
        defer { jni.ReleaseStringChars(env, s, chars) }
        return String(utf16CodeUnits: chars, count: Int(jni.GetStringLength(env, s)))
    }

    let args = (try? JSONSerialization.jsonObject(with: Data(string(argsJson).utf8))) as? [String: String] ?? [:]
    switch Bridge.callBlocking(string(method), args) {
    case .success(let json):
        let units = Array(json.utf16)
        return jni.NewString(env, units, jsize(units.count))
    case .failure(let error):
        _ = jni.ThrowNew(env, jni.FindClass(env, "java/lang/RuntimeException"), "\(error)")
        return nil
    }
}
#endif
