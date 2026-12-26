// Zen Installer: builds "NFS Most Wanted.app" on this Mac from the player's own copy of the game.
// It runs mac/setup_wiiu.sh (tools, translation of the game's code, compile) and mac/launcher/build.sh (the app),
// shows the progress and keeps the Mac awake meanwhile. It holds no game files and downloads none.
import AppKit
import Darwin
import Foundation
import SwiftUI
import UniformTypeIdentifiers

private let accent = Color(red: 0.36, green: 0.55, blue: 0.98)

enum Stage: Int, CaseIterable {
    case mac, vulkan, sources, tools, gameCode, program, app, cleanup

    var title: String {
        switch self {
        case .mac: return "Checking the Mac and build tools"
        case .vulkan: return "Graphics libraries (Vulkan, MoltenVK)"
        case .sources: return "Runtime sources"
        case .tools: return "Recompiler"
        case .gameCode: return "Translating the game's code"
        case .program: return "Compiling the game (the long step)"
        case .app: return "Making the app"
        case .cleanup: return "Freeing space (build tools and files)"
        }
    }

    /// The "== ..." headings mac/setup_wiiu.sh prints.
    static func from(heading: String) -> Stage? {
        if heading.hasPrefix("Checking the Mac") { return .mac }
        if heading.hasPrefix("Vulkan SDK") || heading.hasPrefix("Graphics libraries") { return .vulkan }
        if heading.hasPrefix("Sources") { return .sources }
        if heading.hasPrefix("Tools") { return .tools }
        if heading.hasPrefix("Game code") { return .gameCode }
        if heading.hasPrefix("Game program") { return .program }
        return nil
    }
}

enum Phase: Equatable {
    case idle, running, failed(String), done
}

/// The engine's folder and program names, as the build window and "Copy log" show them.
enum BuildNames {
    static let shownAs = [("ttt2", "nfs"), ("tekken", "engine")]
    static func shown(_ line: String) -> String {
        shownAs.reduce(line) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive) }
    }
}

final class InstallerModel: ObservableObject {
    @Published var repoRoot: URL?
    @Published var isAppleSilicon = false
    @Published var hasCommandLineTools = false
    @Published var hasHomebrew = false
    @Published var freeGB: Double = 0
    @Published var gameURL: URL?
    @Published var gameProblem: String?
    @Published var destination: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Applications")
    @Published var phase: Phase = .idle
    @Published var stage: Stage = .mac
    @Published var log: [String] = []
    @Published var startedAt: Date?

    static let neededGB: Double = 8
    private var process: Process?
    private var activity: NSObjectProtocol?
    private var partial = ""

    var appURL: URL { destination.appendingPathComponent("NFS Most Wanted.app") }

    var ready: Bool {
        repoRoot != nil && isAppleSilicon && hasCommandLineTools && hasHomebrew && freeGB >= Self.neededGB
            && gameURL != nil && gameProblem == nil
    }

    init() {
        if let txt = Bundle.main.url(forResource: "repo_root", withExtension: "txt"),
           let path = try? String(contentsOf: txt, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           FileManager.default.fileExists(atPath: path + "/mac/setup_wiiu.sh") {
            repoRoot = URL(fileURLWithPath: path)
        }
        checkMac()
        // Unattended use: "Zen Installer.app" --args --game /path/to/game.wua [--build]
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--game"), i + 1 < args.count {
            setGame(URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath))
            if args.contains("--build") {
                DispatchQueue.main.async { [weak self] in self?.build() }
            }
        }
    }

    static var logFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Zen Installer.log")
    }

    private var logFile: FileHandle?

    func checkMac() {
        var sys = utsname()
        uname(&sys)
        let machine = withUnsafeBytes(of: &sys.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        isAppleSilicon = machine.hasPrefix("arm64")
        hasCommandLineTools = run("/usr/bin/xcode-select", ["-p"]) == 0
            && FileManager.default.fileExists(atPath: "/Library/Developer/CommandLineTools/usr/bin/swiftc")
            || FileManager.default.fileExists(atPath: "/Applications/Xcode.app")
        hasHomebrew = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].contains {
            FileManager.default.isExecutableFile(atPath: $0)
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        if let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let bytes = values.volumeAvailableCapacityForImportantUsage {
            freeGB = Double(bytes) / 1_000_000_000
        }
    }

    private func run(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    func installCommandLineTools() {
        _ = run("/usr/bin/xcode-select", ["--install"])
    }

    func chooseGame() {
        let panel = NSOpenPanel()
        panel.title = "Choose your game"
        panel.message = "Your Need for Speed: Most Wanted U as a .wua file, or an extracted folder with code, content and meta."
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        setGame(url)
    }

    func setGame(_ url: URL) {
        gameURL = url
        gameProblem = nil
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        if isDir.boolValue {
            if findHawaiiRPX(in: url) == nil {
                gameProblem = "No code/Hawaii.rpx in this folder. Choose the game's folder (the one with code, content and meta) or a .wua file."
            }
        } else if url.pathExtension.lowercased() != "wua" {
            gameProblem = "This is not a .wua file. Encrypted dumps (.wud, .wux, or NUS files with a title key) must be converted to .wua in Cemu first (see the README)."
        }
    }

    private func findHawaiiRPX(in dir: URL) -> URL? {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil,
                                                     options: [.skipsHiddenFiles]) else { return nil }
        for case let url as URL in e {
            if e.level > 4 { e.skipDescendants(); continue }
            if url.lastPathComponent == "Hawaii.rpx" && url.deletingLastPathComponent().lastPathComponent == "code" {
                return url
            }
        }
        return nil
    }

    func chooseDestination() {
        let panel = NSOpenPanel()
        panel.title = "Where should the app go?"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = destination
        guard panel.runModal() == .OK, let url = panel.url else { return }
        destination = url
    }

    // MARK: Build

    func build() {
        guard ready, let root = repoRoot, let game = gameURL, phase != .running else { return }
        log = []
        partial = ""
        stage = .mac
        phase = .running
        startedAt = Date()
        let logURL = Self.logFileURL
        try? FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        logFile = try? FileHandle(forWritingTo: logURL)
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled],
            reason: "Building NFS Most Wanted")
        try? FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let setup = root.appendingPathComponent("mac/setup_wiiu.sh").path
        let launcher = root.appendingPathComponent("mac/launcher/build.sh").path
        launch([setup, game.path], in: root) { [weak self] status in
            guard let self else { return }
            guard status == 0 else { return self.finish(failure: "The build stopped (exit code \(status)). The log below says why.") }
            self.stage = .app
            self.launch([launcher, self.destination.path], in: root) { [weak self] status in
                guard let self else { return }
                guard status == 0 else { return self.finish(failure: "Making the app failed (exit code \(status)).") }
                self.stage = .cleanup
                let cleanup = root.appendingPathComponent("mac/cleanup_build.sh").path
                let appPath = self.appURL.path
                self.launch([cleanup, "--all"], in: root, extraEnv: ["NFS_APP": appPath]) { [weak self] _ in
                    self?.finish(failure: nil)  // the game is built either way; a failed clean-up only leaves files behind
                }
            }
        }
    }

    private func launch(_ args: [String], in dir: URL, extraEnv: [String: String] = [:],
                        then: @escaping (Int32) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = args
        p.currentDirectoryURL = dir
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + (env["PATH"] ?? "")
        env["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        for (k, v) in extraEnv { env[k] = v }
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty else { return }
            let text = String(decoding: data, as: UTF8.self)
            DispatchQueue.main.async { self?.append(text) }
        }
        p.terminationHandler = { proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            let rest = pipe.fileHandleForReading.readDataToEndOfFile()
            DispatchQueue.main.async { [weak self] in
                if !rest.isEmpty { self?.append(String(decoding: rest, as: UTF8.self)) }
                then(proc.terminationStatus)
            }
        }
        do {
            try p.run()
            setpgid(p.processIdentifier, p.processIdentifier)  // so Cancel can stop the compilers it starts
            process = p
        } catch {
            finish(failure: "Could not start \(args.first ?? "the build"): \(error.localizedDescription)")
        }
    }

    /// The window shows this game's names; the log file keeps the build's real paths.
    private func append(_ text: String) {
        logFile?.write(Data(text.utf8))
        let joined = partial + text.replacingOccurrences(of: "\r", with: "\n")
        var lines = joined.components(separatedBy: "\n")
        partial = lines.removeLast()
        for line in lines {
            if line.hasPrefix("== "), let s = Stage.from(heading: String(line.dropFirst(3))) { stage = s }
            log.append(BuildNames.shown(line))
        }
        if log.count > 4000 { log.removeFirst(log.count - 3000) }
    }

    private func finish(failure: String?) {
        process = nil
        logFile?.write(Data("\n== \(failure ?? "Done")\n".utf8))
        try? logFile?.close()
        logFile = nil
        if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
        if let failure { phase = .failed(failure) } else { phase = .done }
    }

    func cancel() {
        guard let p = process, p.isRunning else { return }
        kill(-p.processIdentifier, SIGTERM)
        p.terminate()
    }

    func copyLog() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(log.joined(separator: "\n"), forType: .string)
    }

    func openGame() {
        NSWorkspace.shared.open(appURL)
    }
}

// MARK: - Views

struct CheckRow: View {
    let ok: Bool
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(ok ? Color.green : Color.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct InstallerView: View {
    @StateObject private var model = InstallerModel()
    private let brewCommand =
        "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if model.repoRoot == nil {
                Text("This installer was moved away from its folder. Open Install.command in the downloaded folder again.")
                    .foregroundStyle(.red)
            } else if model.phase == .idle {
                setupForm
            } else {
                progressView
            }
        }
        .padding(22)
        .frame(width: 620)
        .frame(minHeight: 560)
        .tint(accent)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if model.phase == .idle { model.checkMac() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(accent.opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: "car.fill").font(.title2).foregroundStyle(accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Zen Recomp Installer").font(.title3.weight(.semibold))
                Text("Need for Speed: Most Wanted U, built natively for this Mac from your own copy")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var setupForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("1. This Mac") {
                VStack(alignment: .leading, spacing: 8) {
                    CheckRow(ok: model.isAppleSilicon, title: "Apple silicon (M1 or newer)",
                             detail: model.isAppleSilicon ? "" : "Intel Macs are not supported.")
                    HStack {
                        CheckRow(ok: model.hasCommandLineTools, title: "Apple's Command Line Tools",
                                 detail: model.hasCommandLineTools ? "" : "Apple's compilers. Install them, then come back here.")
                        Spacer()
                        if !model.hasCommandLineTools {
                            Button("Install") { model.installCommandLineTools() }
                        }
                    }
                    HStack(alignment: .top) {
                        CheckRow(ok: model.hasHomebrew, title: "Homebrew",
                                 detail: model.hasHomebrew ? "" : "Installs the build tools (cmake, ninja, SDL3). Copy the command, paste it in Terminal, press Return, then come back here.")
                        Spacer()
                        if !model.hasHomebrew {
                            Button("Copy command") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(brewCommand, forType: .string)
                                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"))
                            }
                        }
                    }
                    CheckRow(ok: model.freeGB >= InstallerModel.neededGB,
                             title: String(format: "%.0f GB free", model.freeGB),
                             detail: model.freeGB >= InstallerModel.neededGB ? "" : "The build needs about \(Int(InstallerModel.neededGB)) GB.")
                    Button("Check again") { model.checkMac() }.controlSize(.small)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }

            GroupBox("2. Your game") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(model.gameURL?.lastPathComponent ?? "No game chosen")
                            .foregroundStyle(model.gameURL == nil ? .secondary : .primary)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Choose\u{2026}") { model.chooseGame() }
                    }
                    if let problem = model.gameProblem {
                        Text(problem).font(.caption).foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("A .wua file (from Cemu) or an extracted folder with code, content and meta. Tested: USA release, WUP-P-ANSE, no update.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                guard let item = providers.first else { return false }
                _ = item.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { model.setGame(url) } }
                }
                return true
            }

            GroupBox("3. Install") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(model.destination.path.replacingOccurrences(
                            of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Change\u{2026}") { model.chooseDestination() }
                    }
                    Text("Afterwards it removes what only the build needed (about 750 MB): its files and the tools it installed. The app keeps its own copies of the libraries the game needs. Tools you had before are left alone.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Takes 45 to 90 minutes on an M1 with 8 GB (less on newer Macs). The build downloads Apple's free command line tools and installs cmake, ninja, SDL3, zstd and the graphics libraries (Vulkan, MoltenVK, shaderc; about 50 MB) with Homebrew, and builds SPIRV-Cross. Your game stays on this Mac.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }

            HStack {
                Spacer()
                Button {
                    model.build()
                } label: {
                    Label("Build NFS Most Wanted", systemImage: "hammer.fill").frame(minWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!model.ready)
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var progressView: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Stage.allCases, id: \.rawValue) { s in
                    HStack(spacing: 8) {
                        stageIcon(s).frame(width: 16)
                        Text(s.title)
                            .foregroundStyle(s.rawValue <= model.stage.rawValue || model.phase == .done ? .primary : .secondary)
                    }
                }
            }
            if let start = model.startedAt, model.phase == .running {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let s = Int(ctx.date.timeIntervalSince(start))
                    Text(String(format: "Elapsed %d:%02d:%02d. Keep the Mac plugged in; it will not sleep while this runs.",
                                s / 3600, s / 60 % 60, s % 60))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            logView
            HStack {
                switch model.phase {
                case .running:
                    Button("Cancel", role: .destructive) { model.cancel() }
                case .failed(let why):
                    Text(why).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Copy log") { model.copyLog() }
                    Button("Back") { model.phase = .idle }
                case .done:
                    Text("Done. NFS Most Wanted is in \(model.destination.lastPathComponent).")
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.appURL]) }
                    Button("Open Game") { model.openGame() }.buttonStyle(.borderedProminent)
                case .idle:
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    private func stageIcon(_ s: Stage) -> some View {
        if model.phase == .done || s.rawValue < model.stage.rawValue {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        } else if s == model.stage {
            if case .failed = model.phase {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
            } else {
                ProgressView().controlSize(.small)
            }
        } else {
            Image(systemName: "circle").foregroundStyle(.secondary)
        }
    }

    private var logView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.log.suffix(600).enumerated()), id: \.offset) { i, line in
                        Text(line.isEmpty ? " " : line)
                            .font(.system(size: 10.5, design: .monospaced))
                            .textSelection(.enabled)
                            .id(i)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .frame(minHeight: 240)
            .onChange(of: model.log.count) { _ in
                proxy.scrollTo(min(model.log.count, 600) - 1, anchor: .bottom)
            }
        }
    }
}

@main
struct ZenInstallerApp: App {
    var body: some Scene {
        WindowGroup("Zen Installer") {
            InstallerView()
        }
        .windowResizability(.contentSize)
    }
}
