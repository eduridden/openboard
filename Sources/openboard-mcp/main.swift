import BoardKit
import Foundation

// An MCP server on stdin and stdout: one JSON-RPC message per line. An agent's app starts it and closes stdin to stop it.
let server = Server(store: .standard)
while let line = readLine() {
    guard let reply = server.reply(to: line) else { continue }
    FileHandle.standardOutput.write(Data((reply + "\n").utf8))
}
