import Foundation

/// Runs another program and waits for its answer, never longer than `timeout`.
enum Command {
    struct Failure: Error { let status: Int32 }

    @discardableResult
    static func run(_ executable: URL, _ arguments: [String], environment: [String: String] = ProcessInfo.processInfo.environment,
                    timeout: TimeInterval) throws -> Data {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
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
        return data
    }
}

/// Things only their own program can delete. They skip the Trash, so they are never preselected.
public enum ToolJob: Sendable, Equatable, Codable {
    case dockerBuildCache
    /// Layers left without a name by newer builds, and used by no container.
    case dockerDanglingImages
    case simulatorRuntime(id: String)

    var isValid: Bool { if case .simulatorRuntime(let id) = self { UUID(uuidString: id) != nil } else { true } }
}

/// Apple's simulator tool and Docker, when they are installed. Neither is ever started or installed by looking.
public struct DeveloperTools: Sendable, Equatable {
    var simctl: URL?
    var docker: URL?
    public init(simctl: URL? = nil, docker: URL? = nil) { self.simctl = simctl; self.docker = docker }

    static func locate(home: URL) -> DeveloperTools {
        func first(_ paths: [String]) -> URL? {
            paths.first(where: FileManager.default.isExecutableFile).map { URL(filePath: $0) }
        }
        // Not through /usr/bin/xcrun: without Xcode it opens an install dialog.
        let chosen = try? FileManager.default.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link")
        return DeveloperTools(
            simctl: first([chosen, "/Applications/Xcode.app/Contents/Developer"].compactMap { $0.map { "\($0)/usr/bin/simctl" } }),
            docker: first(["/opt/homebrew/bin/docker", "/usr/local/bin/docker", "\(home.path)/.docker/bin/docker",
                           "\(home.path)/.orbstack/bin/docker", "/Applications/Docker.app/Contents/Resources/bin/docker"]))
    }

    /// A pretend Mac has pretend tools, so nothing in a test can reach the real ones.
    static func pretend(in root: URL) -> DeveloperTools {
        DeveloperTools(simctl: root.appending(path: "bin/simctl"), docker: root.appending(path: "bin/docker"))
    }

    // MARK: Simulators

    struct Simulator: Sendable, Equatable {
        var id: String, name: String, system: String, isAvailable: Bool, isBooted: Bool, booted: Date?
    }

    /// nil when there is no Xcode or its service does not answer.
    func simulators() -> [Simulator]? {
        struct Answer: Decodable {
            struct Device: Decodable { var udid: String, name: String, state: String, isAvailable: Bool?, lastBootedAt: String? }
            var devices: [String: [Device]]
        }
        guard let simctl, let data = try? Command.run(simctl, ["list", "-j", "devices"], timeout: 40),
              let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return nil }
        return answer.devices.flatMap { runtime, devices in
            devices.map { d in
                Simulator(id: d.udid, name: d.name, system: Self.system(runtime), isAvailable: d.isAvailable ?? false,
                          isBooted: d.state != "Shutdown", booted: d.lastBootedAt.flatMap(Self.date))
            }
        }
    }

    /// "com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4" is iOS 27.2.
    static func system(_ runtime: String) -> String {
        let words = (runtime.components(separatedBy: ".").last ?? runtime).split(separator: "-")
        let version = words.dropFirst().prefix { $0.allSatisfy(\.isNumber) }.joined(separator: ".")
        let name = words.first.map { $0 == "xrOS" ? "visionOS" : String($0) } ?? runtime
        return version.isEmpty ? name : "\(name) \(version)"
    }

    struct Runtime: Sendable, Equatable { var id: String, name: String, size: Int64, used: Date? }

    func runtimes() -> [Runtime] {
        struct Image: Decodable {
            var identifier: String, version: String, build: String, runtimeIdentifier: String
            var sizeBytes: Int64?, deletable: Bool?, lastUsedAt: String?
        }
        guard let simctl, let data = try? Command.run(simctl, ["runtime", "list", "-j"], timeout: 40),
              let images = try? JSONDecoder().decode([String: Image].self, from: data) else { return [] }
        return images.values.filter { $0.deletable == true }.map {
            Runtime(id: $0.identifier, name: "\(Self.system($0.runtimeIdentifier)) (\($0.build))", size: $0.sizeBytes ?? 0, used: $0.lastUsedAt.flatMap(Self.date))
        }
    }

    private static func date(_ text: String) -> Date? { try? Date(text, strategy: .iso8601) }

    /// Drops the tool's record of a simulator whose folder is already gone for good.
    func forget(simulator id: String) {
        guard let simctl, UUID(uuidString: id) != nil else { return }
        _ = try? Command.run(simctl, ["delete", id], timeout: 60)
    }

    // MARK: Docker

    struct DockerWaste: Sendable, Equatable { var buildCache: Int64 = 0, danglingImages: Int64 = 0 }

    /// nil when Docker is not installed or not running.
    func dockerWaste() -> DockerWaste? {
        struct Answer: Decodable {
            struct Image: Decodable { var Repository: String, Containers: String, UniqueSize: String }
            struct Cache: Decodable { var InUse: String?, Shared: String?, Size: String }
            var Images: [Image]?, BuildCache: [Cache]?
        }
        guard let docker, let data = try? Command.run(docker, ["system", "df", "-v", "--format", "json"], timeout: 40),
              let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return nil }
        return DockerWaste(
            buildCache: (answer.BuildCache ?? []).filter { $0.InUse != "true" && $0.Shared != "true" }.reduce(0) { $0 + Self.bytes($1.Size) },
            danglingImages: (answer.Images ?? []).filter { $0.Repository == "<none>" && $0.Containers == "0" }.reduce(0) { $0 + Self.bytes($1.UniqueSize) })
    }

    /// Docker writes sizes as "13.32kB" or "5.015GB".
    static func bytes(_ text: String) -> Int64 {
        let number = text.prefix { $0.isNumber || $0 == "." }
        let unit: Double = switch text.dropFirst(number.count).trimmingCharacters(in: .whitespaces).lowercased() {
        case "b": 1
        case "kb": 1e3
        case "mb": 1e6
        case "gb": 1e9
        case "tb": 1e12
        default: 0
        }
        return Int64((Double(number) ?? 0) * unit)
    }

    // MARK: Deleting

    func run(_ job: ToolJob) throws {
        do {
            switch job {
            // Containers and volumes hold real data, so neither command here can reach them.
            case .dockerBuildCache: try Command.run(need(docker), ["builder", "prune", "--all", "--force"], timeout: 600)
            case .dockerDanglingImages: try Command.run(need(docker), ["image", "prune", "--force"], timeout: 600)
            case .simulatorRuntime(let id):
                // The tool would shut open simulators down without asking.
                guard let all = simulators() else { throw SafetyError.toolFailed }
                guard !all.contains(where: \.isBooted) else { throw SafetyError.appIsRunning }
                try Command.run(need(simctl), ["runtime", "delete", id], timeout: 600)
            }
        } catch let error as SafetyError { throw error } catch { throw SafetyError.toolFailed }
    }

    private func need(_ tool: URL?) throws -> URL {
        guard let tool else { throw SafetyError.toolFailed }
        return tool
    }
}
