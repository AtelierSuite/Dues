import Foundation
import XCTest

struct Stage {
    let arguments: [String]
    let english: String
    let japanese: String
    var actions: [Action]

    init(_ english: String, _ japanese: String, _ arguments: [String] = [], _ actions: [Action] = []) {
        self.arguments = arguments
        self.english = english
        self.japanese = japanese
        self.actions = actions
    }
}

enum Action {
    case tap(String, String)
    case wait(String, String)
    case press(Double, Double)
    case hold(String, String)
}

final class AppStoreScreenshots: XCTestCase {
    let environment = ProcessInfo.processInfo.environment
    var language = "en"
    var device = "iPhone"
    var directory: URL!
    var command: URL!
    let identifier = "com.tsubuzaki.AtelierScreenshots.Dues"

    var stages: [String: Stage] {
        [
            "01-receipts": Stage("Dinner with Yuuka", "ユウカと夕食", ["-ScreenshotScreen", "receipts"]),
            "02-receipt": Stage("Game Club Dinner", "ゲーム開発部の夕食会", ["-ScreenshotScreen", "receipt"]),
            "03-pdf": Stage("Preview", "プレビュー", ["-ScreenshotScreen", "pdf"]),
            "04-iou": Stage("Net", "相殺", ["-ScreenshotScreen", "iou"]),
            "05-search": Stage("Steak", "ステーキ", ["-ScreenshotScreen", "search-items"]),
            "06-people": Stage("Yuuka", "ユウカ", ["-ScreenshotScreen", "search-people"]),
            "07-item": Stage("Split Method", "分け方", ["-ScreenshotScreen", "receipt", "-ScreenshotSplit", "YES"]),
            "08-more": Stage("Settings", "設定", ["-ScreenshotScreen", "more"])
        ]
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let path = environment["SCREENSHOT_DIR"], !path.isEmpty else { throw XCTSkip("Run capture.sh") }
        directory = URL(fileURLWithPath: path)
        command = URL(fileURLWithPath: try XCTUnwrap(environment["AGENT_DEVICE"]))
        device = try XCTUnwrap(environment["DEVICE"])
        language = try XCTUnwrap(environment["SCREENSHOT_LANGUAGE"])
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func localized(_ english: String, _ japanese: String) -> String { language == "ja" ? japanese : english }

    @discardableResult
    func drive(_ arguments: [String]) throws -> String {
        let task = Process()
        task.executableURL = command
        task.arguments = arguments
        let output = Pipe()
        task.standardOutput = output
        task.standardError = output
        try task.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let message = String(decoding: data, as: UTF8.self)
        guard task.terminationStatus == 0 else {
            throw NSError(domain: "AppStoreScreenshots", code: Int(task.terminationStatus), userInfo: [NSLocalizedDescriptionKey: message])
        }
        return message
    }

    func testScreens() throws {
        let plan = try XCTUnwrap(environment["SCREENSHOT_IDS"]).split(separator: ",").map(String.init)
        let only = Set((environment["ONLY"] ?? "").split(separator: ",").map(String.init))
        XCTAssertEqual(Set(plan), Set(stages.keys))
        XCTAssertTrue(plan.count == 8)
        XCTAssertTrue(only.isSubset(of: Set(plan)))
        guard only.isSubset(of: Set(plan)), Set(plan) == Set(stages.keys), plan.count == 8 else { return }
        var first = true
        for name in plan where only.isEmpty || only.contains(name) {
            print("Staging \(device)/\(language)/\(name)")
            let stage = try XCTUnwrap(stages[name])
            var args = ["-AppleLanguages", "(\(language))", "-AppleLocale", localized("en_US", "ja_JP"),
                        "-ScreenshotMode", "YES", "-HidesAllTips", "YES", "-ScreenshotAppearance", "light"]
            args += stage.arguments
            let launch = ["open", identifier, "--relaunch", "--no-snapshot"] + args.flatMap { ["--launch-args", $0] }
            if first {
                try drive(launch)
                try drive(["wait", "stable", "500", "30000"])
                try drive(["home"])
                first = false
            }
            try drive(launch)
            for action in stage.actions { try perform(action) }
            let anchor = localized(stage.english, stage.japanese)
            try drive(["wait", "text", anchor, "20000"])
            try drive(["wait", "stable", "500", "30000"])
            let tree = try drive(["snapshot"])
            XCTAssertTrue(tree.contains(identifier), "Unexpected foreground app for \(name)")
            XCTAssertTrue(tree.localizedCaseInsensitiveContains(anchor), "Expected \(anchor) in \(name)")
            XCTAssertFalse(tree.contains("Permission Alert"))
            if let audit = environment["SCREENSHOT_HIERARCHY"] {
                let folder = URL(fileURLWithPath: audit).appendingPathComponent("\(device)/\(language)")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try tree.write(to: folder.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
            }
            try capture(name)
        }
    }

    func element(_ label: String) throws -> String {
        try drive(["wait", "text", label, "20000"])
        let tree = try drive(["snapshot", "-i"])
        let matches = tree.split(separator: "\n").filter { line in
            line.split(separator: "\"", omittingEmptySubsequences: false).dropFirst().first.map(String.init) == label
        }
        let target = try XCTUnwrap(matches.first(where: { $0.contains("[button]") }) ?? matches.first, "No element for \(label)")
        return String(try XCTUnwrap(target.split(separator: " ").first))
    }

    func perform(_ action: Action) throws {
        switch action {
        case .wait(let english, let japanese):
            try drive(["wait", "text", localized(english, japanese), "20000"])
        case .tap(let english, let japanese):
            let label = localized(english, japanese)
            try drive(["press", try element(label), "--settle"])
        case .press(let x, let y):
            try drive(["press", String(x), String(y), "--settle"])
        case .hold(let english, let japanese):
            let label = localized(english, japanese)
            try drive(["longpress", try element(label), "--settle"])
        }
    }

    func capture(_ name: String) throws {
        let pending = directory.appendingPathComponent(".\(name)-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: pending) }
        try drive(["screenshot", pending.path, "--pixel-density", device == "iPhone" ? "3" : "2", "--normalize-status-bar"])
        let data = try Data(contentsOf: pending)
        XCTAssertGreaterThan(data.count, 10000)
        try data.write(to: directory.appendingPathComponent("\(name).png"), options: .atomic)
    }
}

let suite = XCTestSuite(forTestCaseClass: AppStoreScreenshots.self)
suite.run()
guard let result = suite.testRun, result.executionCount == 1, result.hasSucceeded, result.skipCount == 0 else { exit(1) }
