import Darwin
import Foundation

/// Whether macOS lets this program see everything (Full Disk Access). There is no question to ask macOS, only places that open with it and not without.
/// Trying them never prompts.
public enum FullAccess: Sendable, Equatable {
    case given, missing
    /// None of the places is there, so nothing can be said. Nobody is bothered then, and nothing is walked that could raise a question.
    case unknown

    /// More than one, because macOS moves them: on macOS 27 the first of these is gone from some Macs, and relying on it alone said "no" to people who had given the access.
    static func places(in home: URL) -> [String] {
        [home.path + "/Library/Application Support/com.apple.TCC/TCC.db", "/Library/Application Support/com.apple.TCC/TCC.db", home.path + "/.Trash"]
    }

    public static func look(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> FullAccess { look(at: places(in: home)) }

    static func look(at places: [String]) -> FullAccess {
        var wasRefused = false
        for p in places {
            let fd = open(p, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
            if fd >= 0 { close(fd); return .given }
            if errno == EPERM || errno == EACCES { wasRefused = true }
        }
        return wasRefused ? .missing : .unknown
    }
}
