import XCTest
@testable import CabureCore

final class NaturalSearchTests: XCTestCase {
    func testPhrases() throws {
        let suite = "Natural-" + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let cases = [
            "catalago lightroom": "ext:lrcat",
            "catálogos do Lightroom Classic": "ext:lrcat",
            "projetos do Adobe Premiere Pro": "ext:prproj",
            "arquivos Photoshop": "ext:psd;psb",
            "extensão .heic": "ext:heic",
            "imagens pequenas": "kind:image size:<1mb",
            "aspect ratio portrait": "orientation:portrait",
            "pastas que contenham vídeos verticais": "contains:kind:video orientation:portrait",
            "vídeos para reels": "kind:video ratio:9:16",
            "imagens entre 1 e 5 MB": "kind:image size:1mb..5mb",
            "vídeos 4K com menos de 30 segundos": "kind:video resolution:3840x2160 duration:<30s",
            "fotos menores que 800 pixels": "kind:image pixels:<800",
            "PDFs maiores que 10 MB": "ext:pdf size:>10mb",
            "documentos modificados hoje": "kind:doc dm:today",
            "imagens em \"/Fotos/Férias 2026\"": "kind:image in:\"/Fotos/Férias 2026\""
        ]
        for (phrase, expected) in cases {
            let plan = NaturalSearch(phrase, preferences: preferences)
            XCTAssertEqual(plan.query, expected, phrase)
            XCTAssertEqual(plan.remaining, "", phrase)
        }
        for text in ["", "invoice", "lightroomnotes", "kind:image size:<1mb", "[documentos]"] {
            XCTAssertNil(NaturalSearch(text, preferences: preferences).query)
        }
        preferences.set("imóveis = /Volumes/Test Drive/Imoveis\nraw = cr2;nef", forKey: "naturalAliases")
        preferences.set(5, forKey: "naturalSmallMB")
        XCTAssertEqual(NaturalSearch("raw pequenos", preferences: preferences).query, "ext:cr2;nef size:<5mb")
        let phrase = "Encontre nas pastas dos imóveis os vídeos verticais menores que 500 MB modificados nos últimos 30 dias."
        XCTAssertEqual(NaturalSearch(phrase, preferences: preferences).query,
                       "kind:video in:\"/Volumes/Test Drive/Imoveis\" orientation:portrait size:<500mb dm:30d")
    }

    func testInvalidFilters() {
        for filter in ["pixels:10mb", "duration:-1m..0s", "duration:>infs", "resolution:0x80"] {
            XCTAssertFalse(Query.parse(filter).diagnostics.isEmpty)
        }
    }
}
