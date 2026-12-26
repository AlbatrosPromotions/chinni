import Foundation
import IOKit.pwr_mgt

/// Somebody asked macOS not to let the Mac sleep.
public struct Waker: Sendable, Equatable, Identifiable {
    public var id: pid_t { pid }
    public var pid: pid_t
    public var name: String
    public var since: Date
    /// The screen stays lit as well.
    public var keepsScreen: Bool
    public init(pid: pid_t, name: String, since: Date, keepsScreen: Bool) { self.pid = pid; self.name = name; self.since = since; self.keepsScreen = keepsScreen }

    struct Claim { var pid: pid_t, process: String, type: String, name: String, since: Date, behalf: pid_t? }

    static func read(_ running: [Running]) -> [Waker] {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess, let all = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        let claims = all.flatMap { pid, list in
            list.compactMap { a -> Claim? in
                guard let type = a["AssertType"] as? String, (a["AssertLevel"] as? Int ?? 255) != 0 else { return nil }
                return Claim(pid: pid.int32Value, process: a["Process Name"] as? String ?? "", type: type, name: a["AssertName"] as? String ?? "",
                             since: a["AssertStartWhen"] as? Date ?? .now, behalf: (a["AssertionOnBehalfOfPID"] as? Int).map(pid_t.init))
            }
        }
        return sort(claims, running: running)
    }

    /// macOS holds claims of its own all the time (the screen is lit, a hand is on the mouse). Those explain nothing and are left out.
    static func sort(_ claims: [Claim], running: [Running]) -> [Waker] {
        let byPid = Dictionary(running.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
        var out: [pid_t: Waker] = [:]
        for c in claims {
            let screen = ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"].contains(c.type)
            guard screen || ["PreventUserIdleSystemSleep", "NoIdleSleepAssertion", "PreventSystemSleep"].contains(c.type) else { continue }
            guard !["powerd", "WindowServer", "sharingd", "coreaudiod", "runningboardd"].contains(c.process) || c.behalf != nil, c.name != "Handoff" else { continue }
            // The tool that holds the claim matters less than the one that asked for it.
            var pid = c.behalf ?? c.pid
            if let owner = byPid[pid]?.owner, byPid[owner] != nil { pid = owner }
            let name = byPid[pid].map(Program.name) ?? c.process
            var w = out[pid] ?? Waker(pid: pid, name: name, since: c.since, keepsScreen: false)
            w.since = min(w.since, c.since)
            w.keepsScreen = w.keepsScreen || screen
            out[pid] = w
        }
        return out.values.sorted { $0.since < $1.since }
    }
}

/// An app with all its helpers, or one of the system's own services.
public struct Program: Sendable, Equatable, Identifiable {
    /// The process that stands for the whole.
    public var id: Running.ID
    public var name: String
    /// The app's bundle, for its icon. Empty when it is not an app.
    public var bundle: String
    /// Shares of one core.
    public var cpu: Double
    public var memory: Int64
    /// Watts.
    public var power: Double
    public var processes: Int
    /// Belongs to macOS, so it is never offered to be closed.
    public var isSystem: Bool
    /// Came with Xcode and serves it unseen.
    public var isOfXcode = false
    /// A developer's tool. Closing it could throw work away, so its project is shown instead.
    public var tool: Tool?
    public var project: String?
    /// Bytes a second, from and to the disk and the network. Only a recorded moment knows them.
    public var disk = 0.0, network = 0.0
    /// Tools at work inside it that are not part of the app itself, busiest first: what a terminal was running.
    public var inside: [String] = []
    /// How much more memory it held than a minute before.
    public var grown: Int64 = 0
    /// Something that is not part of the app runs in it: a shell, a tool. Closing the app would end that too.
    public var hasGuests = false
    public init(id: Running.ID, name: String, bundle: String = "", cpu: Double = 0, memory: Int64 = 0, power: Double = 0, processes: Int = 1, isSystem: Bool = false,
                tool: Tool? = nil, project: String? = nil) {
        self.id = id; self.name = name; self.bundle = bundle; self.cpu = cpu; self.memory = memory; self.power = power; self.processes = processes; self.isSystem = isSystem; self.tool = tool; self.project = project
    }

    /// Closing it could cut an agent off in the middle of its work: a tool, or Claude, which runs Claude Code in its own windows.
    public var holdsWork: Bool { tool != nil || (bundle as NSString).lastPathComponent == "Claude.app" }
    /// Works for a project: a tool, or an app with tools at work inside it.
    public var isForProjects: Bool { tool != nil || !inside.isEmpty || Self.showsSimulators(name) || Self.runsContainers(name, bundle) }
    static func runsContainers(_ name: String, _ bundle: String) -> Bool {
        bundle.hasSuffix("/Docker.app") || ["limactl", "com.docker.backend", "com.apple.Virtualization.VirtualMachine"].contains(name)
    }

    static func bundle(of path: String) -> String {
        guard let end = path.range(of: ".app/") else {
            // Steam runs from a folder that is an app in all but its name.
            guard let inside = path.range(of: "/Contents/MacOS/") else { return "" }
            let folder = String(path[..<inside.lowerBound])
            return (folder as NSString).pathExtension.isEmpty ? folder : ""
        }
        let outer = String(path[..<end.lowerBound]) + ".app", rest = String(path[end.upperBound...])
        // Xcode carries whole apps and tools that are not Xcode to anybody: the Simulator, Instruments, Python, git.
        guard rest.hasPrefix("Contents/Developer/") || rest.hasPrefix("Contents/Applications/") else { return outer }
        let inner = bundle(of: rest)
        return inner.isEmpty ? "" : outer + "/" + inner
    }
    static func isSystem(_ p: Running) -> Bool {
        !p.isMine || ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/"].contains { p.path.hasPrefix($0) } || p.path.isEmpty
    }
    /// Xcode 27 shows them in DeviceHub.
    static func showsSimulators(_ name: String) -> Bool { name == "Simulator" || name == "DeviceHub" }
    static func isOfXcode(_ p: Running) -> Bool { p.path.hasPrefix("/Library/Developer/") }
    static func name(_ p: Running) -> String {
        let b = bundle(of: p.path)
        if b.isEmpty { return p.name }
        let name = ((b as NSString).lastPathComponent as NSString).deletingPathExtension
        // On a Mac that was updated the file still has the old name.
        return name == "Chinni" ? "Cubeam" : name
    }

    static func gather(_ all: [Running], rate: [Running.ID: Double], power: [Running.ID: Double], roles: [pid_t: Workshop.Role] = [:]) -> [Program] {
        let byPid = Dictionary(all.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
        var out: [String: Program] = [:]
        for p in all {
            let head = byPid[p.owner] ?? p
            let bundle = bundle(of: head.path), system = isSystem(head)
            // Workers of one system service come and go under one name.
            // Every Claude Code session answers for itself, but to the person they are one program.
            let role = roles[head.pid]
            let key = role?.tool == .claude ? "claude" : !bundle.isEmpty ? bundle : system ? "system:" + head.name : "\(head.pid)"
            var g = out[key] ?? Program(id: head.id, name: name(head), bundle: bundle, processes: 0, isSystem: system,
                                        tool: role?.tool, project: role?.tool == .claude ? nil : role?.project)
            g.isOfXcode = isOfXcode(head)
            g.cpu += rate[p.id] ?? 0
            g.power += power[p.id] ?? 0
            g.memory += p.memory
            g.processes += 1
            if !bundle.isEmpty, !g.hasGuests, p.pid != head.pid, !p.path.hasPrefix(bundle + "/"), !isSystem(p) { g.hasGuests = true }
            out[key] = g
        }
        return Array(out.values)
    }
}
