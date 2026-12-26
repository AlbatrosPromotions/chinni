import Foundation

/// What Xcode, simulators, Docker and package managers leave behind.
///
/// Ticked beforehand: only what its own tool brings back by itself on the next build or install.
/// Left to the person: anything holding data, needing a device or a long download, or that programs run from.
public struct DeveloperScanner: Sendable {
    struct Place: Sendable {
        let url: URL
        let group: Phrase
        let note: Phrase
        let verdict: Verdict
        /// The name of the row, or of what its folders are when each is listed apart.
        var label: String?
        /// The folder stays and every item inside it is a row of its own.
        var each = false
        /// Then only those whose names begin like this.
        var prefix = ""
        /// Not touched while one of these apps is open.
        var owners: [String] = []
        /// Better explanations for folders known by name.
        var notes: [String: Phrase] = [:]
        /// Folders inside it that belong to another section.
        var except: Set<String> = []
    }

    static let xcode: Phrase = "Xcode", simulators: Phrase = "Simulyatorlar", packages: Phrase = "Paketlar keşi", editors: Phrase = "Kod muharrirlari"
    /// Their system is gone, so nothing in them can be opened any more.
    public static let deadSimulators: Phrase = "Oçilmaydigan simulyatorlar"
    static let android: Phrase = "Android", docker: Phrase = "Docker", other: Phrase = "Boşqa keş"

    static func places(in w: Workspace) -> [Place] {
        func h(_ p: String) -> URL { w.home.appending(path: p) }
        let ide = ["com.apple.dt.Xcode"], again: Phrase = "Kerak bölsa, özi qayta yuklaydi"
        let history: Phrase = "Kodingiz özgarişlari tarixi (Local History) ham şu yerda"
        let browsers: Phrase = "Sinov brauzerlari, keyin qölda qayta yuklanadi"
        func cache(_ path: String, _ label: String, _ note: Phrase? = nil, _ verdict: Verdict = .safe) -> Place {
            Place(url: h(path), group: packages, note: note ?? again, verdict: verdict, label: label)
        }
        func editor(_ app: String, _ name: String, _ id: String) -> [Place] {
            [("CachedData", tr("yiğilgan kod")), ("Cache", tr("keş")), ("CachedExtensionVSIXs", tr("kengaytma fayllari"))].map {
                Place(url: h("Library/Application Support/\(app)/\($0.0)"), group: editors, note: "\(name) özi qayta yaratadi", verdict: .safe, label: "\(name): \($0.1)", owners: [id])
            }
        }
        return [
            Place(url: h("Library/Developer/Xcode/DerivedData"), group: xcode, note: "Yiğiş natijasi, Xcode qayta yiğadi", verdict: .safe, each: true, owners: ide),
            Place(url: h("Library/Developer/Xcode/UserData/Previews"), group: xcode, note: "Xcode qayta yaratadi", verdict: .safe, label: "SwiftUI Previews", owners: ide),
            Place(url: h("Library/Developer/Xcode/DocumentationCache"), group: xcode, note: "Xcode qayta yuklaydi", verdict: .safe, label: tr("Hujjatlar keşi"), owners: ide),
            Place(url: h("Library/Developer/Xcode/Archives"), group: xcode, note: "Çiqarilgan ilova nusxalari, qayta tiklanmaydi", verdict: .review, label: tr("Arxiv"), each: true, owners: ide),
            Place(url: h("Library/Developer/Xcode/iOS DeviceSupport"), group: xcode, note: "Şu versiyali iPhone ulansa, qayta köçiriladi", verdict: .review, label: tr("iPhone fayllari"), each: true, owners: ide),
            Place(url: h("Library/Developer/Xcode/watchOS DeviceSupport"), group: xcode, note: "Şu versiyali soat ulansa, qayta köçiriladi", verdict: .review, label: tr("Apple Watch fayllari"), each: true, owners: ide),
            Place(url: h("Library/Developer/CoreSimulator/Caches"), group: simulators, note: "Simulyator oçilganda qayta yaratiladi", verdict: .safe, label: tr("Simulyator keşi"), each: true, owners: ["com.apple.iphonesimulator", "com.apple.dt.Devices"]),
            Place(url: h("Library/Developer/XCTestDevices"), group: simulators, note: "Avtomatik sinovdan qolgan simulyator nusxasi", verdict: .review, label: tr("Sinov nusxasi"), each: true, owners: ide),

            cache(".npm/_cacache", "npm"),
            cache(".npm/_npx", tr("npx vositalari"), "Hozir işlayotgan vosita şu yerdan oçilgan bölişi mumkin", .review),
            cache("Library/Caches/Yarn", "Yarn"),
            cache(".yarn/berry/cache", tr("Yarn (yangi)"), "Loyihalar kutubxonani şu yerdan oçadi", .review),
            cache("Library/Caches/pnpm", "pnpm"),
            cache("Library/pnpm/store", tr("pnpm ombori"), "Loyihalar bilan umumiy, kamroq joy böşaşi mumkin", .review),
            cache(".bun/install/cache", "Bun"),
            cache("Library/Caches/Homebrew", "Homebrew"),
            cache("Library/Caches/pip", "pip"),
            cache("Library/Caches/pypoetry", "Poetry", "Python loyihalarining kutubxonalari ham şu yerda", .review),
            cache("Library/Caches/composer", "Composer"),
            cache(".composer/cache", tr("Composer (eski joyi)")),
            cache("Library/Caches/org.swift.swiftpm", tr("Swift paketlari")),
            cache("Library/Caches/CocoaPods", "CocoaPods"),
            cache("Library/Caches/org.carthage.CarthageKit", "Carthage"),
            cache("Library/Caches/go-build", tr("Go yiğiş keşi"), "Go qayta yiğadi"),
            cache(".cargo/registry", "Cargo"),
            cache(".cargo/git", "Cargo (git)"),
            cache(".gradle/caches", "Gradle"),
            cache(".gradle/wrapper/dists", tr("Gradle versiyalari")),
            cache(".m2/repository", "Maven", "Özingiz örnatgan kutubxonalar ham bölişi mumkin", .review),
            cache(".pub-cache/hosted", tr("Dart va Flutter"), "Loyihalarda qaytadan pub get kerak böladi", .review),
            cache(".nuget/packages", "NuGet"),
            cache("Library/Caches/node-gyp", "node-gyp"),
            cache("Library/Caches/typescript", "TypeScript"),
            cache("Library/Caches/electron", "Electron"),
            cache("Library/Caches/electron-builder", "electron-builder"),
            cache("Library/Caches/ms-playwright", "Playwright", browsers, .review),
            cache("Library/Caches/ms-playwright-go", "Playwright (Go)", browsers, .review),
            cache("Library/Caches/Cypress", "Cypress", browsers, .review),

            Place(url: h(".android/cache"), group: android, note: again, verdict: .safe, label: tr("Android SDK keşi"), owners: ["com.google.android.studio"]),
            // Its small .ini stays behind, so an emulator taken back out of the Trash works again.
            Place(url: h(".android/avd"), group: android, note: "Emulyator, içida ilovalari va maʼlumotlari bor", verdict: .review, label: tr("Emulyator"), each: true, owners: ["com.google.android.studio"]),
            Place(url: h("Library/Android/sdk/system-images"), group: android, note: "Emulyatorlar şu tizim bilan işlaydi, qayta yuklanadi", verdict: .review, label: tr("Tizim fayli"), each: true, owners: ["com.google.android.studio"]),
        ] + editor("Code", "VS Code", "com.microsoft.VSCode") + [
            // The history of the person's code lies among their caches, and nothing makes that anew.
            Place(url: h("Library/Caches/JetBrains"), group: editors, note: history, verdict: .review, each: true),
            Place(url: h("Library/Caches/Google"), group: editors, note: history, verdict: .review, each: true, prefix: "AndroidStudio", owners: ["com.google.android.studio"]),
            Place(url: h(".cache"), group: other, note: "Nima ekanini bilsangiz, tanlang", verdict: .review, each: true, notes: [
                "puppeteer": browsers, "uv": "uvx vositalari şu yerdan oçilgan bölişi mumkin",
            ], except: AgentScanner.claimed(in: ".cache")),
        ]
    }

    /// The place an item belongs to, and nothing deeper: a row is either a whole place or a direct child of one.
    static func place(of url: URL, in w: Workspace) -> Place? {
        let path = SafetyGuard.canonical(url).path, parent = SafetyGuard.canonical(url).deletingLastPathComponent().path
        return places(in: w).first {
            $0.each ? Workspace.real($0.url).path == parent && !url.lastPathComponent.hasPrefix(".") && !$0.except.contains(url.lastPathComponent) && url.lastPathComponent.hasPrefix($0.prefix) : SafetyGuard.canonical($0.url).path == path
        }
    }

    /// Whether somebody codes or works with AI agents on this Mac. Everyone else is spared these sections.
    /// One sign is enough: a section too many only takes a row, one too few would hide what fills the disk.
    public static func isUsed(in w: Workspace) -> Bool {
        let fm = FileManager.default
        func has(_ path: String) -> Bool { fm.fileExists(atPath: w.home.appending(path: path).path) }
        let folders = [".npm", ".yarn", ".bun", ".cargo", ".gradle", ".android", ".docker", ".vscode", ".cursor", ".claude", ".codex", ".codeium", ".gemini", ".copilot", ".ollama", ".lmstudio", ".gitconfig",
                       "go", "Library/Developer/Xcode", "Library/Developer/CoreSimulator", "Library/Android", "Library/pnpm", "Library/Caches/Homebrew"]
        if folders.contains(where: has) { return true }
        if ["Claude", "Codex", "Cursor", "Windsurf", "Antigravity", "Code"].contains(where: { has("Library/Application Support/\($0)") }) { return true }
        let apps = ["Xcode", "Visual Studio Code", "Cursor", "Windsurf", "Docker", "Android Studio", "iTerm", "Zed", "Sublime Text", "GitHub Desktop", "PhpStorm", "WebStorm", "PyCharm", "IntelliJ IDEA", "Unity Hub", "Claude", "Codex", "Ollama", "LM Studio"]
        return w.applicationFolders.contains { folder in apps.contains { fm.fileExists(atPath: folder.appending(path: "\($0).app").path) } }
    }

    static func simulatorFolder(in w: Workspace) -> URL { w.home.appending(path: "Library/Developer/CoreSimulator/Devices") }

    let workspace: Workspace
    let runningApps: Set<String>
    public init(_ workspace: Workspace, runningApps: Set<String>) {
        self.workspace = workspace
        self.runningApps = runningApps
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress)
        async let folders = folders(meter), devices = devices(meter), direct = direct(meter)
        return try await (folders + devices + direct).sorted { $0.size > $1.size }
    }

    private func folders(_ meter: ProgressMeter) async throws -> [CleanItem] {
        var jobs: [(URL, Place)] = []
        for place in Self.places(in: workspace) {
            if place.each {
                let children = (try? FileManager.default.contentsOfDirectory(at: place.url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
                jobs += children.filter { !place.except.contains($0.lastPathComponent) && $0.lastPathComponent.hasPrefix(place.prefix) }.map { ($0, place) }
            } else { jobs.append((place.url, place)) }
        }
        let running = runningApps, open = OpenFiles.now()
        return try await concurrentMap(jobs) { url, place -> CleanItem? in
            var st = stat()
            // A link means the person keeps this cache somewhere else on purpose.
            guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) != S_IFLNK else { return nil }
            meter.note(path: url.path)
            let measure = try TreeWalker.measure(url)
            guard measure.size >= 1_000_000 else { return nil }
            let warning: Phrase? = !running.isDisjoint(with: place.owners) ? "Ilova hozir oçiq, avval yoping" : open.touch(url) ? "Hozir işlatilmoqda, işi tugagaç tozalang" : nil
            let verdict = warning == nil ? place.verdict : .review
            meter.note(path: url.path, bytes: measure.size, items: 1)
            return CleanItem(url: url, kind: .developer, name: Self.name(url, place), group: place.group,
                             note: warning ?? place.notes[url.lastPathComponent] ?? place.note,
                             size: measure.size, lastUsed: measure.newest == .distantPast ? nil : measure.newest,
                             verdict: verdict, preselected: verdict == .safe)
        }.compactMap { $0 }
    }

    private static func name(_ url: URL, _ place: Place) -> String {
        guard place.each else { return place.label ?? url.lastPathComponent }
        var name = url.lastPathComponent
        for tail in [".noindex", ".avd"] where name.hasSuffix(tail) { name.removeLast(tail.count) }
        // Xcode adds 28 letters to every project's name.
        if place.group == xcode, let cut = name.lastIndex(of: "-"), name[cut...].count == 29 { name = String(name[..<cut]) }
        return place.label.map { "\($0): \(name)" } ?? name
    }

    private func devices(_ meter: ProgressMeter) async throws -> [CleanItem] {
        let tools = workspace.tools, folder = Self.simulatorFolder(in: workspace)
        guard let all = tools.simulators() else { return [] }
        return try await concurrentMap(all) { s -> CleanItem? in
            let url = folder.appending(path: s.id)
            let measure = try TreeWalker.measure(url)
            // A simulator never opened holds next to nothing.
            guard measure.size >= (s.isAvailable ? 50_000_000 : 1_000_000) else { return nil }
            meter.note(path: url.path, bytes: measure.size, items: 1)
            return CleanItem(url: url, kind: .simulator(id: s.id), name: "\(s.name), \(s.system)", group: s.isAvailable ? Self.simulators : Self.deadSimulators,
                             note: s.isBooted ? "Hozir oçiq, avval öçiring" : s.isAvailable ? "Içida sinov ilovalari va maʼlumotlari bor" : "\(s.system) örnatilmagan, bu simulyator oçilmaydi",
                             size: measure.size, lastUsed: s.booted ?? (measure.newest == .distantPast ? nil : measure.newest),
                             verdict: s.isBooted ? .blocked : .review)
        }.compactMap { $0 }
    }

    /// Things without a folder of their own to move, deleted by the tool that made them.
    private func direct(_ meter: ProgressMeter) async throws -> [CleanItem] {
        let tools = workspace.tools
        func row(_ id: String, _ job: ToolJob, _ name: String, _ group: Phrase, _ note: Phrase, _ size: Int64, _ used: Date? = nil) -> CleanItem {
            CleanItem(url: URL(filePath: "/tool/\(id)"), kind: .tool(job), name: name, group: group, note: "Savatsiz öçadi. \(note)", size: size, lastUsed: used, verdict: .review)
        }
        var rows = tools.runtimes().map {
            row("runtime/\($0.id)", .simulatorRuntime(id: $0.id), tr("\($0.name) tizimi"), Self.simulators, "Kerak bölsa, Xcodeʼdan qayta yuklanadi", $0.size, $0.used)
        }
        if let waste = tools.dockerWaste() {
            rows.append(row("docker/cache", .dockerBuildCache, tr("Yiğiş keşi"), Self.docker, "Keyingi yiğişda qayta yaratiladi", waste.buildCache))
            rows.append(row("docker/images", .dockerDanglingImages, tr("Nomsiz qolgan obrazlar"), Self.docker, "Ularni heç bir konteyner işlatmaydi", waste.danglingImages))
        }
        rows.removeAll { $0.size < 1_000_000 }
        for r in rows { meter.note(path: r.name, bytes: r.size, items: 1) }
        return rows
    }
}
