import Foundation
import CabureCore

/// Accept only search predicates, never paths, content expressions or arbitrary model output.
struct LocalSearchModel {
    let provider: String
    let model: String

    init(_ preferences: UserDefaults) {
        provider = preferences.string(forKey: "naturalProvider") ?? "off"
        model = preferences.string(forKey: provider == "ollama" ? "naturalOllama" : "naturalStudio")
            ?? (provider == "ollama" ? "qwen3.5:4b-nvfp4" : "")
    }

    var enabled: Bool { provider == "ollama" || provider == "studio" }

    static func validated(_ filters: [String]) -> String? {
        let allowed = ["kind", "ext", "size", "dm", "orientation", "ratio", "resolution", "duration", "pixels"]
        var keys = Set<String>()
        guard (1...8).contains(filters.count) else { return nil }
        for token in filters {
            guard token.utf8.count <= 100, token.range(of: #"^[a-z0-9:.;<>_-]+$"#, options: .regularExpression) != nil else { return nil }
            let body = token.hasPrefix("contains:") ? String(token.dropFirst(9)) : token
            let parts = body.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, allowed.contains(String(parts[0])), keys.insert(String(parts[0])).inserted else { return nil }
            if parts[0] == "ext", parts[1].range(of: #"^[a-z0-9_-]+(;[a-z0-9_-]+)*$"#, options: .regularExpression) == nil { return nil }
            if body != token && !["ext", "kind"].contains(String(parts[0])) { return nil }
        }
        let query = filters.joined(separator: " ")
        return Query.parse(query).diagnostics.isEmpty ? query : nil
    }

    private struct Response: Decodable {
        struct Message: Decodable { let content: String }
        struct Choice: Decodable { let message: Message }
        let message: Message?
        let choices: [Choice]?
    }
    private struct Prediction: Decodable { let filters: [String] }

    func suggest(_ text: String) async throws -> String? {
        let ollama = provider == "ollama"
        guard enabled, !model.isEmpty, !model.lowercased().contains("cloud"), text.count <= 512 else { return nil }
        let address = ollama ? "http://127.0.0.1:11434/api/chat" : "http://127.0.0.1:1234/v1/chat/completions"
        let schema: [String: Any] = [
            "type": "object", "required": ["filters"], "additionalProperties": false,
            "properties": ["filters": ["type": "array", "items": ["type": "string"]]]
        ]
        let prompt = """
        Translate the file search into JSON {"filters":["..."]}. Return only requested predicates.
        Use kind:image, kind:video, kind:audio, kind:doc, ext:pdf;docx, size:<1mb, dm:7d,
        orientation:portrait, orientation:landscape, ratio:9:16, resolution:1920x1080, pixels:<1080,
        duration:>60s. For folders use contains:kind:video or contains:ext:pdf instead of kind or ext.
        Substitute actual extensions, numeric values and units as requested. Never guess extra filters.
        If uncertain return {"filters":[]}. Example: songs -> {"filters":["kind:audio"]}.
        """
        var body: [String: Any] = ["model": model, "stream": false,
            "messages": [["role": "system", "content": prompt], ["role": "user", "content": text]]]
        if ollama {
            body["think"] = false
            body["format"] = schema
            body["options"] = ["temperature": 0, "num_predict": 128, "num_ctx": 2048]
        } else {
            body["temperature"] = 0
            body["max_tokens"] = 128
            body["response_format"] = ["type": "json_schema", "json_schema": ["name": "search", "strict": true, "schema": schema]]
        }
        var request = URLRequest(url: URL(string: address)!, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let session = URLSession(configuration: .ephemeral, delegate: LoopbackOnly(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let json = decoded.message?.content ?? decoded.choices?.first?.message.content else { return nil }
        return Self.validated(try JSONDecoder().decode(Prediction.self, from: Data(json.utf8)).filters)
    }
}

private final class LoopbackOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
