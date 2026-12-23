import BoardKit
import Foundation

/// The protocol half: JSON-RPC in, JSON-RPC out. The tools themselves are in `Tools`.
///
/// MCP dropped its opening handshake in 2026-07-28, and apps move over at their own pace, so both forms are answered: a
/// request that carries its version in `_meta` is the new form, and one that doesn't is the old.
final class Server {
    static let current = "2026-07-28"
    /// Versions with a handshake, newest first.
    static let earlier = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    static let info: JSONValue = ["name": "openboard", "title": "OpenBoard", "version": "1.3.0"]

    private var tools: Tools
    private let encoder = JSONEncoder()

    init(store: Store) {
        tools = Tools(store: store)
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    }

    /// The answer to one line, or nil when it needs none.
    func reply(to line: String) -> String? {
        guard !line.trimmed.isEmpty else { return nil }
        let answer: JSONValue?
        switch try? JSONDecoder().decode(JSONValue.self, from: Data(line.utf8)) {
        case nil:
            answer = error(.null, -32700, "That isn't JSON.")
        case .array(let batch)?:
            let answers = batch.compactMap(answer(to:))
            answer = answers.isEmpty ? nil : .array(answers)
        case let message?:
            answer = self.answer(to: message)
        }
        return answer.flatMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) }
    }

    private func answer(to message: JSONValue) -> JSONValue? {
        guard let method = message["method"]?.text else {
            // Something with an id and no method is an answer to a request, and this server never makes any.
            return message["id"] == nil ? error(.null, -32600, "That isn't a request.") : nil
        }
        // A message without an id is a notification, which gets no answer.
        guard let id = message["id"] else { return nil }
        let params = message["params"] ?? [:]
        let meta = params["_meta"]
        let version = meta?["io.modelcontextprotocol/protocolVersion"]?.text
        if let version, version != Self.current {
            return error(id, -32022, "Unsupported protocol version", [
                "supported": [.string(Self.current)], "requested": .string(version),
            ])
        }
        if let name = meta?["io.modelcontextprotocol/clientInfo"]?["name"]?.text { tools.introduce(name) }

        switch method {
        case "initialize":
            if let name = params["clientInfo"]?["name"]?.text { tools.introduce(name) }
            let asked = params["protocolVersion"]?.text ?? ""
            return result(id, [
                "protocolVersion": .string(Self.earlier.contains(asked) ? asked : Self.earlier[0]),
                "capabilities": ["tools": [:]],
                "serverInfo": Self.info,
                "instructions": .string(Tools.instructions),
            ])
        case "server/discover":
            return result(id, [
                "supportedVersions": [.string(Self.current)],
                "capabilities": ["tools": [:]],
                "instructions": .string(Tools.instructions),
                "ttlMs": 3_600_000, "cacheScope": "private",
            ], modern: true)
        case "ping":
            return result(id, [:])
        case "tools/list":
            var list: [String: JSONValue] = ["tools": .array(Tools.all.map(\.description))]
            if version != nil { (list["ttlMs"], list["cacheScope"]) = (3_600_000, "private") }
            return result(id, list, modern: version != nil)
        case "tools/call":
            guard let name = params["name"]?.text, let tool = Tools.all.first(where: { $0.name == name }) else {
                return error(id, -32602, "There is no tool called \(params["name"]?.text ?? "that").")
            }
            // A refused edit is a result, not a protocol error, so the agent reads why and can correct itself.
            var fields: [String: JSONValue]
            do {
                fields = ["content": .array(try tools.call(tool, params["arguments"] ?? [:]))]
            } catch {
                var text = error.localizedDescription
                switch (error as? BoardError)?.kind {
                case .unreadableFile: text += " Tell the user. Don't open or change the file yourself."
                case .missingFile: text += " Tell the user. Don't create, move or restore any file yourself."
                default: break
                }
                fields = ["content": [["type": "text", "text": .string(text)]], "isError": true]
            }
            return result(id, fields, modern: version != nil)
        default:
            return error(id, -32601, "This server has no method \(method).")
        }
    }

    private func result(_ id: JSONValue, _ fields: [String: JSONValue], modern: Bool = false) -> JSONValue {
        var fields = fields
        if modern {
            fields["resultType"] = "complete"
            fields["_meta"] = ["io.modelcontextprotocol/serverInfo": Self.info]
        }
        return ["jsonrpc": "2.0", "id": id, "result": .object(fields)]
    }

    private func error(_ id: JSONValue, _ code: Int64, _ message: String, _ data: JSONValue? = nil) -> JSONValue {
        var error: [String: JSONValue] = ["code": .int(code), "message": .string(message)]
        error["data"] = data
        return ["jsonrpc": "2.0", "id": id, "error": .object(error)]
    }
}
