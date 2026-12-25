import Darwin
import Foundation

/// Runs a program so that macOS asks what *it* may do, not what the program that started it may do.
/// Without that, the menu bar would be judged by its own rights, and Full Disk Access is given to Chinni.app only.
public enum OwnName {
    /// What it printed, or nil when it failed or took longer than `limit` seconds.
    public static func run(_ program: String, _ words: [String], limit: Double = 30) -> String? {
        var pipes: [Int32] = [0, 0]
        guard pipe(&pipes) == 0 else { return nil }
        defer { close(pipes[0]) }
        var actions: posix_spawn_file_actions_t?, attributes: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)
        defer { posix_spawn_file_actions_destroy(&actions); posix_spawnattr_destroy(&attributes) }
        posix_spawn_file_actions_adddup2(&actions, pipes[1], 1)
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT))
        // Not in any public header. Without it the program still runs, only with fewer rights.
        if let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_spawnattrs_setdisclaim") {
            _ = unsafeBitCast(f, to: (@convention(c) (UnsafeMutablePointer<posix_spawnattr_t?>, Int32) -> Int32).self)(&attributes, 1)
        }
        var arguments: [UnsafeMutablePointer<CChar>?] = ([program] + words).map { strdup($0) } + [nil]
        defer { arguments.forEach { free($0) } }
        var pid = pid_t(0)
        let ok = posix_spawn(&pid, program, &actions, &attributes, &arguments, environ)
        close(pipes[1])
        guard ok == 0 else { return nil }
        let child = pid
        let late = DispatchWorkItem { kill(child, SIGTERM) }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + limit, execute: late)
        let data = (try? FileHandle(fileDescriptor: pipes[0], closeOnDealloc: false).readToEnd()) ?? Data()
        var status: Int32 = 0
        while waitpid(child, &status, 0) == -1, errno == EINTR {}
        late.cancel()
        return status == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}
