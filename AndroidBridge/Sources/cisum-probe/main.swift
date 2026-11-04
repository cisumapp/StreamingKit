import BridgeCore
import Foundation

// Usage: cisum-probe <method> key=value ...
// e.g.   cisum-probe youtube.search query="daft punk"
let argv = CommandLine.arguments.dropFirst()
guard let method = argv.first else {
    print("usage: cisum-probe <method> key=value ...")
    exit(2)
}
var args: [String: String] = [:]
for pair in argv.dropFirst() {
    let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
    if parts.count == 2 { args[parts[0]] = parts[1] }
}

switch Bridge.callBlocking(method, args) {
case .success(let json): print(json)
case .failure(let error): print("error: \(error)"); exit(1)
}
