import XCTest
@testable import VoiceNod

final class NodTests: XCTestCase {
    /// Joue un signal à 30 Hz et compte les déclenchements.
    private func run(_ d: NodDetector = NodDetector(), seconds: Double, _ f: (Double) -> (Double, Double, Double)) -> Int {
        var d = d, hits = 0
        for i in 0..<Int(seconds * 30) {
            let t = Double(i) / 30, v = f(t)
            if d.feed(t: t, x: v.0, y: v.1, z: v.2) { hits += 1 }
        }
        return hits
    }
    /// Un hochement de 0,6 s commençant à `at`.
    private func nod(_ t: Double, at: Double, amp: Double = 2) -> Double {
        (at...(at + 0.6)).contains(t) ? amp * sin(2 * .pi * (t - at) / 0.6) : 0
    }

    func testNodFiresOnceInBothDirections() {
        XCTAssertEqual(run(seconds: 3) { (0, self.nod($0, at: 1), 0) }, 1)
        XCTAssertEqual(run(seconds: 3) { (0, self.nod($0, at: 1, amp: -2), 0) }, 1)
    }
    func testIgnoresShakeTiltWalkingAndLookingDown() {
        XCTAssertEqual(run(seconds: 3) { (self.nod($0, at: 1, amp: 3), 0.3, 0) }, 0)
        XCTAssertEqual(run(seconds: 3) { (0, self.nod($0, at: 1), self.nod($0, at: 1)) }, 0)
        XCTAssertEqual(run(seconds: 10) { (0, 0.6 * sin(2 * .pi * 2 * $0), 0) }, 0)
        XCTAssertEqual(run(seconds: 5) { t in (0, (1...1.4).contains(t) ? -2 : (3...3.4).contains(t) ? 2 : 0, 0) }, 0)
    }
    func testDoubleNodRequirement() {
        let two = NodDetector(requiredNods: 2)
        XCTAssertEqual(run(two, seconds: 4) { (0, self.nod($0, at: 1), 0) }, 0)
        XCTAssertEqual(run(two, seconds: 4) { (0, self.nod($0, at: 1) + self.nod($0, at: 1.8), 0) }, 1)
    }
    func testStartThenStop() {
        XCTAssertEqual(run(seconds: 8) { (0, self.nod($0, at: 1) + self.nod($0, at: 5), 0) }, 2)
    }
}

final class TranscriptTests: XCTestCase {
    func testKeepsTextBeforeAPause() {
        var a = TranscriptAssembler()
        a.update("acheter", segmentEnded: false, isFinal: false)
        a.update("Acheter du pain", segmentEnded: true, isFinal: false)
        a.update("et", segmentEnded: false, isFinal: false)
        a.update("et du lait", segmentEnded: true, isFinal: false)
        XCTAssertEqual(a.text, "Acheter du pain et du lait")
        a.update("et du lait", segmentEnded: false, isFinal: true)
        XCTAssertEqual(a.text, "Acheter du pain et du lait")
    }
    func testCumulativeResults() {
        var a = TranscriptAssembler()
        a.update("bonjour", segmentEnded: true, isFinal: false)
        a.update("Bonjour, tout le monde", segmentEnded: false, isFinal: true)
        XCTAssertEqual(a.text, "Bonjour, tout le monde")
    }
    func testEmptyFinalKeepsText() {
        var a = TranscriptAssembler()
        a.update("salut", segmentEnded: false, isFinal: false)
        a.update("", segmentEnded: false, isFinal: true)
        XCTAssertEqual(a.text, "salut")
    }
}

final class RouterTests: XCTestCase {
    private func check(_ s: String, _ d: Destination?, _ body: String, line: UInt = #line) {
        let r = VoiceRouter.parse(s)
        XCTAssertEqual(r.destination, d, line: line)
        XCTAssertEqual(r.body, body, line: line)
    }
    func testRouting() {
        check("Rappel acheter du pain", .reminder, "Acheter du pain")
        check("rappel demain 10 h", .reminder, "Demain 10 h")
        check("Rappelle-moi d'appeler Paul", .reminder, "Appeler Paul")
        check("Rappelle-moi de sortir", .reminder, "Sortir")
        check("WhatsApp j'arrive", .whatsapp, "J'arrive")
        check("Par mail : le compte rendu", .mail, "Le compte rendu")
        check("Rappeler Paul", nil, "Rappeler Paul")
        check("Rappel", nil, "Rappel")
        check("Une idée d'application", nil, "Une idée d'application")
    }
    func testMoment() {
        let d = Date(timeIntervalSince1970: 1_798_156_800)   // 25/12/2026 00:00 UTC
        let f = { MomentFormat.string($0, date: d, timeZone: TimeZone(identifier: "UTC")!) }
        XCTAssertEqual(f("YYYY-MM-DD"), "2026-12-25")
        XCTAssertEqual(f("YYYY/MM-MMMM/[Jour] D"), "2026/12-décembre/Jour 25")
        XCTAssertEqual(f("dddd DD/MM/YY"), "vendredi 25/12/26")
        XCTAssertEqual(f("gggg-[W]ww"), "2026-W52")
    }
}

final class VaultTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    func testAppendPreservesContent() throws {
        let url = root.appendingPathComponent("Journal/a.md")
        try ObsidianVault.append("- un", to: url)
        try Data("# Titre\ndéjà là".utf8).write(to: url)
        try ObsidianVault.append("- deux", to: url)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "# Titre\ndéjà là\n- deux\n")
    }
    func testUnreadableFileIsNotOverwritten() throws {
        let url = root.appendingPathComponent("b.md"), bytes = Data([0xFF, 0xFE, 0xFF])
        try bytes.write(to: url)
        XCTAssertThrowsError(try ObsidianVault.append("x", to: url))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }
    func testDailyNoteFollowsObsidianSettings() throws {
        let d = Date()
        XCTAssertEqual(ObsidianVault.relativePath(settings: .init(), root: root, date: d), MomentFormat.string("YYYY-MM-DD", date: d) + ".md")
        try Data(#"{"folder":"Journal","format":"YYYY/DD"}"#.utf8).write(to: root.appendingPathComponent(".obsidian/daily-notes.json"))
        XCTAssertEqual(ObsidianVault.relativePath(settings: .init(), root: root, date: d), "Journal/" + MomentFormat.string("YYYY/DD", date: d) + ".md")
    }
    func testPathCannotLeaveVault() { XCTAssertEqual(ObsidianVault.cleanPath("../../x"), "x.md") }
    func testRender() { XCTAssertEqual(ObsidianVault.render("- [ ]", text: "pain", date: .now), "- [ ] pain") }
}

/// La vraie page échecs, dans un vrai WKWebView : page, WebAssembly et pont vocal.
@MainActor
final class ChessWebTests: XCTestCase {
    func testStockfishAnswersAMove() async throws {
        let web = AppModel.shared.chess.webView
        try await wait("page") { try await web.evaluateJavaScript("document.querySelectorAll('#playBoard .sq').length") as? Int == 64 }
        _ = try await web.evaluateJavaScript("document.getElementById('typedMove').value = 'e4'; document.getElementById('typedBtn').click(); null")
        try await wait("réponse de Stockfish") {
            try await web.evaluateJavaScript("document.querySelectorAll('#playMoves .mv').length") as? Int == 2
        }
        let media = try await web.evaluateJavaScript("'mediaSession' in navigator") as? Bool
        XCTAssertEqual(media, false)
    }

    func testPositionAnalysis() async throws {
        let web = AppModel.shared.chess.webView
        try await wait("page") { try await web.evaluateJavaScript("document.querySelectorAll('#posBoard .sq').length") as? Int == 64 }
        _ = try await web.evaluateJavaScript("""
        document.getElementById('posFen').value = '6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1';
        document.getElementById('posLoad').click(); document.getElementById('posGo').click(); null
        """)
        try await wait("mat en un") {
            (try await web.evaluateJavaScript("document.getElementById('posResult').textContent") as? String)?.contains("Ra8#") == true
        }
    }

    private func wait(_ what: String, _ ok: () async throws -> Bool) async throws {
        for _ in 0..<120 {
            if (try? await ok()) == true { return }
            try await Task.sleep(for: .milliseconds(500))
        }
        XCTFail("Délai dépassé : \(what)")
    }
}

/// Photographie chaque onglet ; la CI publie les images pour relecture.
@MainActor
final class ScreenshotTests: XCTestCase {
    func testScreens() async throws {
        let dir = URL(fileURLWithPath: "/tmp/voicenod")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let tabs: [(AppModel.Tab, String)] = [(.dictate, "1-dicter"), (.notes, "2-notes"), (.chess, "3-echecs"), (.glasses, "4-lunettes"), (.settings, "5-reglages")]
        for (tab, name) in tabs {
            AppModel.shared.tab = tab
            try await Task.sleep(for: .seconds(2))
            let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first)
            let png = UIGraphicsImageRenderer(bounds: window.bounds).pngData { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try png.write(to: dir.appendingPathComponent(name + ".png"))
            if tab == .chess {   // le contenu web est dessiné par un autre processus
                let web = try await AppModel.shared.chess.webView.takeSnapshot(configuration: nil)
                try web.pngData()?.write(to: dir.appendingPathComponent(name + "-web.png"))
            }
        }
        let link = AppModel.shared.link
        XCTAssertTrue(link.configured, "Le SDK Meta n'a pas démarré : \(link.log)")
        try Data(("association : \(link.registration)\n" + link.log.joined(separator: "\n")).utf8)
            .write(to: dir.appendingPathComponent("journal.txt"))
    }
}
