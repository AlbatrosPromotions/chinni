import Darwin
import Foundation
import Synchronization

/// Files the person's own programs hold open at this moment. A build in progress keeps its cache open.
struct OpenFiles: Sendable {
    private let paths: [String]

    static func now() -> OpenFiles {
        var pids = [pid_t](repeating: 0, count: 8192)
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        var paths: [String] = []
        for pid in pids.prefix(max(0, Int(bytes)) / MemoryLayout<pid_t>.size) where pid > 0 {
            // A program keeps no open file for its own code, yet needs it to the end.
            var own = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
            if proc_pidpath(pid, &own, UInt32(own.count)) > 0 { paths.append(String(cString: own)) }
            let need = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard need > 0 else { continue }
            var list = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(need) / MemoryLayout<proc_fdinfo>.size)
            let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &list, need)
            for fd in list.prefix(max(0, Int(got)) / MemoryLayout<proc_fdinfo>.size) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
                var info = vnode_fdinfowithpath()
                let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
                guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, size) == size else { continue }
                paths.append(withUnsafeBytes(of: &info.pvip.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) })
            }
        }
        return OpenFiles(paths: paths)
    }

    private static let last = Mutex<(at: Date, files: OpenFiles)?>(nil)
    /// Not older than two seconds: asking every program anew for each of a thousand photos would take minutes.
    static func recent() -> OpenFiles {
        if let known = last.withLock({ $0 }), abs(known.at.timeIntervalSinceNow) < 2 { return known.files }
        let files = now()
        last.withLock { $0 = (Date(), files) }
        return files
    }

    func touch(_ url: URL) -> Bool {
        let folder = SafetyGuard.canonical(url).path
        return paths.contains { $0 == folder || $0.hasPrefix(folder + "/") }
    }
}
