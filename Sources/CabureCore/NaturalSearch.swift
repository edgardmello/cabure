import Foundation

/// Converts an explicit request into editable syntax. Ordinary filename queries bypass this layer.
public struct NaturalSearch {
    public let query: String?
    public let remaining: String
    public static func accepts(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 512 && text.range(of: #"\b[a-zA-Z]+:|[\[\]|]"#, options: .regularExpression) == nil
    }

    private static let applications = [
        "lightroom": "lrcat", "lightroom classic": "lrcat", "premiere": "prproj",
        "premiere pro": "prproj", "after effects": "aep", "photoshop": "psd;psb",
        "illustrator": "ai", "blender": "blend", "excel": "xlsx;xls", "word": "docx;doc",
        "powerpoint": "pptx;ppt", "pdf": "pdf", "pdfs": "pdf", "jpeg": "jpg;jpeg",
        "jpg": "jpg", "png": "png", "mp4": "mp4", "mov": "mov"
    ]

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public init(_ text: String, preferences: UserDefaults = .standard) {
        guard Self.accepts(text) else {
            remaining = text
            query = nil
            return
        }
        var phrase = ""
        var filters: [String] = []
        var type: String?
        var aliases = Self.applications
        let custom = preferences.string(forKey: "naturalAliases") ?? ""
        for entry in custom.split(whereSeparator: \.isNewline) {
            let pair = entry.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            guard pair.count == 2, !pair[0].isEmpty else { continue }
            let target = pair[1]
            if target.hasPrefix("/") || target.hasPrefix("~/") {
                guard !target.contains("\"") else { continue }
            } else if target.range(of: #"^[a-zA-Z0-9_-]+(;[a-zA-Z0-9_-]+)*$"#, options: .regularExpression) == nil {
                continue
            }
            aliases[Self.fold(pair[0])] = target
        }

        // Consume complete words so app names never match filename fragments.
        func take(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: #"\b(?:"# + pattern + #")\b"#),
                  let match = regex.firstMatch(in: phrase, range: NSRange(phrase.startIndex..., in: phrase)),
                  let range = Range(match.range, in: phrase) else { return nil }
            let parts = (0..<match.numberOfRanges).map { i in
                Range(match.range(at: i), in: phrase).map { String(phrase[$0]) } ?? ""
            }
            phrase.replaceSubrange(range, with: " ")
            return parts
        }

        let locationPrefix = #"(?:nas? pastas? d[aeo]s?|na pasta|no diretorio|dentro de|em|in)\s+(?:da |do )?"#
        // Extract quoted paths before folding case and accents.
        var source = text
        if let regex = try? NSRegularExpression(pattern: #"\b"# + locationPrefix + #""([^"]+)""#, options: .caseInsensitive),
           let match = regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
           let path = Range(match.range(at: 1), in: source), let range = Range(match.range, in: source) {
            filters.append("in:\"\(source[path])\"")
            source.replaceSubrange(range, with: " ")
        }
        phrase = Self.fold(source).trimmingCharacters(in: CharacterSet(charactersIn: ".,!?"))
        if let ext = take(#"(?:extensao|extension|formato)\s+\.?([a-z0-9_-]+)"#) { type = "ext:" + ext[1] }
        for alias in aliases.keys.sorted(by: { $0.count == $1.count ? $0 < $1 : $0.count > $1.count }) {
            guard let value = aliases[alias] else { continue }
            let pattern = NSRegularExpression.escapedPattern(for: alias)
            if value.contains("/") {
                if take("(?:" + locationPrefix + ")?" + pattern) != nil { filters.append("in:\"\(value)\"") }
            } else if type == nil, take(pattern) != nil {
                type = "ext:" + value.lowercased()
            }
        }
        if let location = take(locationPrefix + #"(?!4k\b|uhd\b|full hd\b|1080p\b|portrait\b|retrato\b|paisagem\b|\d+[:x])([a-z0-9_-]+)"#) {
            filters.append("in:" + location[1])
        }
        let folders = take("pastas?|diretorios?|folders?") != nil
        for (pattern, kind) in [("imagens?|imagem|fotos?|images?|photos?", "image"), ("videos?|filmes?", "video"),
                                ("documentos?|documents?", "doc"), ("audios?|musicas?", "audio")] {
            if take(pattern) != nil, type == nil { type = "kind:" + kind }
        }
        if take("reels?") != nil {
            type = type ?? "kind:video"
            filters.append("ratio:9:16")
        }
        for (pattern, orientation) in [("verticais|vertical|retrato|portrait", "portrait"),
                                       ("horizontais|horizontal|paisagem|landscape", "landscape"),
                                       ("quadrad[ao]s?|square", "square")] {
            if take(pattern) != nil { filters.append("orientation:" + orientation) }
        }
        if let ratio = take(#"(\d+)\s*:\s*(\d+)"#) { filters.append("ratio:\(ratio[1]):\(ratio[2])") }
        if take("4k|uhd") != nil { filters.append("resolution:3840x2160") }
        if take("full hd|1080p") != nil { filters.append("resolution:1920x1080") }
        if let sides = take(#"(\d+)\s*x\s*(\d+)"#) { filters.append("resolution:\(sides[1])x\(sides[2])") }

        let units = #"gb|mb|kb|bytes?|b|pixels?|px|segundos?|seconds?|s|minutos?|minutes?|min|horas?|hours?|h"#
        func addLimit(_ op: String, _ number: String, _ unit: String, _ other: String? = nil) {
            let key: String, suffix: String
            switch unit {
            case "pixels", "pixel", "px": key = "pixels"; suffix = ""
            case "gb", "mb", "kb", "b", "byte", "bytes": key = "size"; suffix = unit.hasPrefix("byte") ? "b" : unit
            default:
                type = type ?? "kind:video"
                key = "duration"
                suffix = String(unit.prefix(1))
            }
            var value = op + number + suffix
            if let other { value += ".." + other + suffix }
            filters.append(key + ":" + value.replacingOccurrences(of: ",", with: "."))
        }
        if let range = take(#"entre\s+(\d+(?:[.,]\d+)?)\s*("# + units + #")?\s+e\s+(\d+(?:[.,]\d+)?)\s*("# + units + ")") {
            if range[2].isEmpty || range[2] == range[4] { addLimit("", range[1], range[4], range[3]) }
            else { phrase += " " + range[0] }
        }
        while let limit = take(#"(menos de|menor(?:es)? (?:que|de)|abaixo de|under|mais de|maior(?:es)? (?:que|de)|acima de|over)\s*(\d+(?:[.,]\d+)?)\s*("# + units + ")") {
            let less = ["men", "aba", "und"].contains(String(limit[1].prefix(3)))
            addLimit(less ? "<" : ">", limit[2], limit[3])
        }
        let small = max(1, min(99999, preferences.object(forKey: "naturalSmallMB") as? Int ?? 1))
        let large = max(small + 1, min(100000, preferences.object(forKey: "naturalLargeMB") as? Int ?? 100))
        if take("pequen[ao]s?|leves?|small") != nil { filters.append("size:<\(small)mb") }
        if take("medi[ao]s?|medium") != nil { filters.append("size:\(small)mb..\(large)mb") }
        if take("grandes?|pesad[ao]s?|large") != nil { filters.append("size:>\(large)mb") }
        if let days = take(#"(?:ultimos|last)\s+(\d+)\s+(?:dias?|days?)"#) { filters.append("dm:" + days[1] + "d") }
        for (pattern, date) in [("hoje|today","today"), ("ontem|yesterday","yesterday"), ("semana passada|last week","lastweek")] {
            if take(pattern) != nil { filters.append("dm:" + date) }
        }
        if let type { filters.insert((folders ? "contains:" : "") + type, at: 0) }
        else if folders { filters.insert("folder:", at: 0) }
        let filler = Set("a as o os de da do das dos e em no nos nas na que com por para me um uma todos todas encontre encontrar buscar busque procure listar liste mostre mostrar arquivos arquivo contem contendo tem tenham contenham catalogo catalogos catalago catalagos catalog catalogs projeto projetos adobe modificados modificadas modificado modificada ultimos nos aspect ratio proporcao orientacao resolucao duracao tamanho and the files with containing".split(separator: " "))
        remaining = phrase.split(whereSeparator: \.isWhitespace).filter { !filler.contains($0) }.joined(separator: " ")
        let result = (filters + (remaining.isEmpty ? [] : [remaining])).joined(separator: " ")
        query = !filters.isEmpty && Query.parse(result).diagnostics.isEmpty ? result : nil
    }
}
