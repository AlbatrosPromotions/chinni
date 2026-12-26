#if DEBUG
import Foundation
import Testing

/// The app these tests were built with, run once with a word of its own for tests and without any window for the person.
enum AppRun {
    static func run(_ arguments: [String]) throws -> (status: Int32, said: String) {
        // The tests are loaded from the bundle beside the app they were built with.
        let image = try #require(#dsohandle.path.map { URL(filePath: $0) }), tests = image.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        #expect(tests.pathExtension == "xctest")
        let p = Process(), out = Pipe(), box = FileManager.default.temporaryDirectory.appending(path: "chinni-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: box) }
        p.executableURL = tests.deletingLastPathComponent().appending(path: "Chinni")
        p.arguments = arguments
        p.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("CHINNI_") }.merging(["CHINNI_SANDBOX": box.path]) { $1 }
        p.standardOutput = out
        try p.run()
        let late = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: late)
        let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        late.cancel()
        return (p.terminationStatus, said)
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
