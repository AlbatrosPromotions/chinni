#if DEBUG
import Foundation
import Testing

/// Test copies run while somebody works on the same Mac. Each kind of window tries to come to the front and to take the keyboard, and none may.
@Suite struct StayBehindTests {
    /// As the app itself, and as the menu bar program, which macOS would let in front.
    @Test(arguments: [[], ["--bar"]]) func neverInFrontAndNeverTakesTheKeyboard(_ kind: [String]) throws {
        // The tests are loaded from the bundle beside the app they were built with.
        let image = try #require(#dsohandle.path.map { URL(filePath: $0) }), tests = image.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        #expect(tests.pathExtension == "xctest")
        let p = Process(), out = Pipe(), box = FileManager.default.temporaryDirectory.appending(path: "stay-behind-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: box) }
        p.executableURL = tests.deletingLastPathComponent().appending(path: "Chinni")
        p.arguments = kind + ["--stay-behind"]
        p.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("CHINNI_") }.merging(["CHINNI_SANDBOX": box.path]) { $1 }
        p.standardOutput = out
        try p.run()
        let late = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: late)
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        late.cancel()
        #expect(p.terminationStatus == 0 && said.contains("stayed behind"), "\(p.terminationStatus): \(said)")
    }
}

private extension UnsafeRawPointer {
    /// The file this piece of code was loaded from.
    var path: String? {
        var info = Dl_info()
        return dladdr(self, &info) == 0 ? nil : info.dli_fname.map { String(cString: $0) }
    }
}
#endif
