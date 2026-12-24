import Foundation

/// Read-mostly git access. Never runs the repository's hooks or file monitor.
public struct Git: Sendable {
    public let executable: URL

    /// nil when git is not installed. Avoids Apple's stub, which would open an install dialog.
    public static func locate() -> Git? {
        for p in ["/opt/homebrew/bin/git", "/usr/local/bin/git", "/Library/Developer/CommandLineTools/usr/bin/git",
                  "/Applications/Xcode.app/Contents/Developer/usr/bin/git"]
        where FileManager.default.isExecutableFile(atPath: p) { return Git(executable: URL(filePath: p)) }
        return nil
    }

    struct Failure: Error { let status: Int32 }

    @discardableResult
    func run(_ arguments: [String], in folder: URL, timeout: TimeInterval = 60) throws -> String {
        let process = Process()
        process.executableURL = executable
        process.arguments = ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-C", folder.path] + arguments
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
        env["GIT_OPTIONAL_LOCKS"] = "0"
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["LC_ALL"] = "C"
        process.environment = env
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let killer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        killer.cancel()
        guard process.terminationStatus == 0 else { throw Failure(status: process.terminationStatus) }
        return String(decoding: data, as: UTF8.self)
    }

    struct Listed { var path: String; var branch: String?; var locked: Bool }

    /// Linked worktrees only; the main checkout, always first, is dropped.
    func linkedWorktrees(of repository: URL) throws -> [Listed] {
        let text = try run(["worktree", "list", "--porcelain", "-z"], in: repository)
        return text.components(separatedBy: "\0\0").dropFirst().compactMap { block in
            var w = Listed(path: "", branch: nil, locked: false)
            for line in block.split(separator: "\0") {
                if line.hasPrefix("worktree ") { w.path = String(line.dropFirst(9)) }
                if line.hasPrefix("branch refs/heads/") { w.branch = String(line.dropFirst(18)) }
                if line == "locked" || line.hasPrefix("locked ") { w.locked = true }
            }
            return w.path.isEmpty ? nil : w
        }
    }

    func count(_ arguments: [String], in folder: URL) throws -> Int {
        Int(try run(["rev-list", "--count"] + arguments, in: folder).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }
}
