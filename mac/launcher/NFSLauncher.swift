import AppKit
import Darwin
import Foundation
import GameController
import SwiftUI

// MARK: - Settings Model

/// One-click graphics presets. Native presets = the game itself at 60, every frame real (2026-12-20: native 1080p held
/// 59.9 on a hot M1 Air). Changing any Advanced graphics option makes it "Custom".
enum GraphicsPreset: String, CaseIterable, Identifiable, Equatable {
    case native720
    case native1080
    case native1440
    case native4k
    case sharp
    case custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .native720: return "Native 720p 60"
        case .native1080: return "Native 1080p 60"
        case .native1440: return "Native 1440p 60"
        case .native4k: return "Native 4K 60"
        case .sharp: return "Sharp (720p + MetalFX)"
        case .custom: return "Custom"
        }
    }

    var subtitle: String {
        switch self {
        case .native720: return "The game at 60, 720p render: coolest, for long sessions on any Apple chip"
        case .native1080: return "The game at 60, 1080p render. Tested: 60 for 26 min on a hot M1 Air"
        case .native1440: return "The game at 60, 1440p render. For Pro and Max chips"
        case .native4k: return "The game at 60, 4K render. For Max and Ultra chips"
        case .sharp: return "The game at 60, 720p upscaled to your screen with MetalFX"
        case .custom: return "Your own mix, set under Advanced graphics"
        }
    }

    /// Applies the preset to the graphics options (no-op for Custom).
    func apply(to s: inout LauncherSettings) {
        switch self {
        case .native720, .native1080, .native1440, .native4k:
            s.metalFXUpscale = false
            s.resolution = self == .native720 ? .balanced : self == .native1080 ? .quality : self == .native1440 ? .r1440 : .r2160
            s.outputResolution = "native"
            // = the tested 26 min native 1080p run (2026-12-20): 2x filtering, reflections every 2nd frame, medium sharpening
            s.filtering = .x2; s.reflections = .every2nd; s.sharpening = .medium
            s.frameRate = .true60
            s.vsync = .on // even frame pacing (with VSync off native 60 averages 60 but ~1 frame in 6 lands early/late)
        case .sharp:
            s.metalFXUpscale = true
            s.resolution = .balanced; s.outputResolution = "native"
            s.filtering = .x2; s.reflections = .every2nd; s.sharpening = .medium
            s.frameRate = .true60
            s.vsync = .on
        case .custom:
            break
        }
        s.graphicsPreset = self
    }

    /// The preset whose values the options match, else Custom.
    static func matching(_ s: LauncherSettings) -> GraphicsPreset {
        for p in [GraphicsPreset.native720, .native1080, .native1440, .native4k, .sharp] {
            var t = s
            p.apply(to: &t)
            if t.metalFXUpscale == s.metalFXUpscale && t.resolution == s.resolution && t.outputResolution == s.outputResolution && t.filtering == s.filtering &&
                t.reflections == s.reflections && t.sharpening == s.sharpening && t.frameRate == s.frameRate { return p }
        }
        return .custom
    }
}

/// This Mac's chip, read once (sysctl/ioreg). Picks the first-run preset; a saved choice is never overridden.
struct MacChip {
    let brand: String      // "Apple M1", "Apple M4 Max"
    let model: String      // "MacBookAir10,1"
    let gpuCores: Int
    let generation: Int    // 1 for M1, 4 for M4, 0 unknown

    static let current = MacChip.read()

    var isFanless: Bool { model.hasPrefix("MacBookAir") }

    var recommendedPreset: GraphicsPreset {
        if gpuCores >= 30 && generation >= 3 { return .native4k }      // M3/M4/M5 Max, Ultra
        if gpuCores >= 14 { return .native1440 }                         // Pro chips, M1/M2 Max
        return .native1080                                               // base chips (M1 Air tested)
    }

    var summary: String {
        let kind = isFanless ? "MacBook Air" : model.replacingOccurrences(of: #"[0-9,]+$"#, with: "", options: .regularExpression)
        let cores = gpuCores > 0 ? ", \(gpuCores)-core GPU" : ""
        return "\(brand) (\(kind)\(cores))"
    }

    private static func sysctl(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return "" }
        return String(cString: buf)
    }

    private static func read() -> MacChip {
        let brand = sysctl("machdep.cpu.brand_string")
        let model = sysctl("hw.model")
        var cores = 0
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        p.arguments = ["-rc", "AGXAccelerator", "-d", "1"]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil {
            let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            p.waitUntilExit()
            if let r = out.range(of: #""gpu-core-count" = ([0-9]+)"#, options: .regularExpression) {
                cores = Int(out[r].filter(\.isNumber)) ?? 0
            }
        }
        var gen = 0
        if let r = brand.range(of: #"M[0-9]+"#, options: .regularExpression) { gen = Int(brand[r].dropFirst()) ?? 0 }
        return MacChip(brand: brand.isEmpty ? "Unknown Mac" : brand, model: model, gpuCores: cores, generation: gen)
    }
}

/// Texture filtering (NFS_ANISO=n forces 2^n x anisotropic filtering; 0 = the game's own).
enum TextureFiltering: String, CaseIterable, Identifiable, Equatable {
    case game = "0", x2 = "1", x4 = "2", x8 = "3", x16 = "4"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .game: return "Game's own"
        case .x2: return "2x"
        case .x4: return "4x"
        case .x8: return "8x"
        case .x16: return "16x"
        }
    }
    static func from(envValue: String?) -> TextureFiltering { TextureFiltering(rawValue: envValue ?? "") ?? .x4 }
}

/// How often car and world reflections are redrawn (NFS_CUBE_THROTTLE).
enum ReflectionUpdates: String, CaseIterable, Identifiable, Equatable {
    case everyFrame = "1", every2nd = "2", every3rd = "3", every4th = "4"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .everyFrame: return "Every frame"
        case .every2nd: return "Every 2nd"
        case .every3rd: return "Every 3rd"
        case .every4th: return "Every 4th"
        }
    }
    static func from(envValue: String?) -> ReflectionUpdates {
        envValue == "0" ? .everyFrame : (ReflectionUpdates(rawValue: envValue ?? "") ?? .every2nd)
    }
}

enum MetalFXResolution: String, CaseIterable, Identifiable, Equatable {
    case r2160
    case r1440
    case quality
    case balanced
    case performance
    case ultra

    var id: String { rawValue }

    var label: String {
        switch self {
        case .r2160: return "4K render (Max/Ultra chips)"
        case .r1440: return "1440p render (Pro/Max chips)"
        case .quality: return "1080p render"
        case .balanced: return "720p render"
        case .performance: return "540p render (cooler)"
        case .ultra: return "360p render (coolest)"
        }
    }

    var scale: String {
        switch self {
        case .r2160: return "3"
        case .r1440: return "2"
        case .quality: return "1.5"
        case .balanced: return "1"
        case .performance: return "0.75"
        case .ultra: return "0.5"
        }
    }

    static func from(preset: String?) -> MetalFXResolution {
        switch preset {
        case "r2160": return .r2160
        case "r1440": return .r1440
        case "quality": return .quality
        case "performance": return .performance
        case "ultra": return .ultra
        default: return .balanced
        }
    }
}

// MetalFX output size (NFS_METALFX_OUT = output lines, or "native" = the screen). The width follows the
// picture's aspect; the game never goes past the screen, and the last step to the screen is a plain blit.
enum OutputResolution {
    struct Option { let value: String; let label: String }

    static func options(aspect: String) -> [Option] {
        let sizes: [(Int, Int)]
        switch aspect {
        case "16:10": sizes = [(1680, 1050), (1920, 1200), (2304, 1440), (2560, 1600), (2880, 1800), (3456, 2160)]
        case "21:9": sizes = [(2560, 1080), (3440, 1440), (3840, 1600), (5120, 2160)]
        case "32:9": sizes = [(3840, 1080), (5120, 1440)]
        default: sizes = [(1920, 1080), (2240, 1260), (2560, 1440), (3200, 1800), (3840, 2160)]
        }
        return [Option(value: "native", label: "Screen size (recommended)")] +
            sizes.map { Option(value: String($0.1), label: "\($0.1)p (\($0.0) x \($0.1))") }
    }

    /// Keeps a choice valid when the aspect changes: the option with the closest height.
    static func nearest(to value: String, aspect: String) -> String {
        guard let h = Int(value) else { return "native" }
        let heights = options(aspect: aspect).compactMap { Int($0.value) }
        return heights.min(by: { abs($0 - h) < abs($1 - h) }).map(String.init) ?? "native"
    }
}

enum AntiAliasingMode: String, CaseIterable, Identifiable, Equatable {
    case off
    case fxaa

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Game's own"
        case .fxaa: return "Extra FXAA"
        }
    }

    static func from(envValue: String?) -> AntiAliasingMode {
        envValue == "fxaa" ? .fxaa : .off
    }
}

enum SharpeningMode: String, CaseIterable, Identifiable, Equatable {
    case off = "0"
    case light = "0.3"
    case medium = "0.5"
    case strong = "0.7"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Off"
        case .light: return "Light"
        case .medium: return "Medium"
        case .strong: return "Strong"
        }
    }

    static func from(envValue: String?) -> SharpeningMode {
        switch envValue {
        case "0.3": return .light
        case "0.5": return .medium
        case "0.7": return .strong
        default: return .off
        }
    }
}

enum PictureShape: String, CaseIterable, Identifiable, Equatable {
    /// The shape that fills this Mac's main screen in full screen (below the notch on notched MacBooks = 16:10).
    static var forScreen: PictureShape {
        guard let sc = NSScreen.main else { return .bars16x9 }
        var h = sc.frame.height
        if #available(macOS 12.0, *) { h -= sc.safeAreaInsets.top }
        guard h > 0 else { return .bars16x9 }
        let r = sc.frame.width / h
        if r >= 3.0 { return .superwide32x9 }
        if r >= 2.1 { return .ultrawide21x9 }
        if r >= 1.7 { return .bars16x9 }
        return .true16x10
    }

    var shortName: String {
        switch self {
        case .bars16x9: return "16:9"
        case .true16x10: return "16:10"
        case .ultrawide21x9: return "21:9"
        case .superwide32x9: return "32:9"
        case .zoomFill: return "zoom"
        case .stretchFill: return "stretch"
        }
    }

    case bars16x9
    case true16x10
    case zoomFill
    case stretchFill
    case ultrawide21x9
    case superwide32x9

    var id: String { rawValue }

    var label: String {
        switch self {
        case .bars16x9: return "16:9 (fills 16:9 screens)"
        case .true16x10: return "16:10 (fills MacBook screens, shows more)"
        case .zoomFill: return "Zoom to fill (cuts sides a little)"
        case .stretchFill: return "Stretch to fill"
        case .ultrawide21x9: return "21:9 ultrawide (experimental)"
        case .superwide32x9: return "32:9 super ultrawide (experimental)"
        }
    }

    var fillValue: String {
        switch self {
        case .bars16x9, .true16x10, .ultrawide21x9, .superwide32x9: return "0"
        case .stretchFill: return "1"
        case .zoomFill: return "2"
        }
    }

    var aspectValue: String {
        switch self {
        case .true16x10: return "16:10"
        case .ultrawide21x9: return "21:9"
        case .superwide32x9: return "32:9"
        default: return "16:9"
        }
    }

    static func from(fill: String?, aspect: String?) -> PictureShape {
        if aspect == "16:10" { return .true16x10 }
        if aspect == "21:9" { return .ultrawide21x9 }
        if aspect == "32:9" { return .superwide32x9 }
        switch fill {
        case "1": return .stretchFill
        case "2": return .zoomFill
        default: return .bars16x9
        }
    }
}

enum FrameRateMode: String, CaseIterable, Identifiable, Equatable {
    case fps30 = "30"
    case smooth60 = "smooth60" // the game at 30 + one blended in-between frame per tick = 60 shown (NFS_SMOOTH60)
    case true60 = "true60" // the game itself at 60 (experimental)
    case true120 = "true120" // the game at 60 + one in-between frame = 120 shown (experimental)

    var id: String { rawValue }

    /// Frame generation to 120 only makes sense on a 120 Hz screen (on 60 Hz it halves the real frames: slow motion).
    var available: Bool { self != .true120 || (NSScreen.main?.maximumFramesPerSecond ?? 60) >= 120 }

    var label: String {
        switch self {
        case .fps30: return "30 fps (the game's own)"
        case .smooth60: return "Smooth 60 (experimental: frame generation)"
        case .true60: return "Native 60 (recommended)"
        case .true120: return "Native 60 + frame generation 120 (experimental)"
        }
    }

    /// TTT2_FPS here is what the game runs at; Smooth 60 writes 30 + NFS_SMOOTH60=1 (the old frame-generation 60, "120", becomes Smooth 60).
    var ttt2FPS: String { self == .smooth60 ? "30" : rawValue }

    static func from(envValue: String?, smooth: String? = nil) -> FrameRateMode {
        if smooth == "1" { return .smooth60 }
        switch envValue {
        case "120": return .smooth60
        case "true60": return .true60
        case "true120": return .true120
        default: return .fps30
        }
    }
}

enum VSyncMode: String, CaseIterable, Identifiable, Equatable {
    case off = "0"
    case on = "1"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Off"
        case .on: return "On"
        }
    }

    static func from(envValue: String?) -> VSyncMode {
        envValue == "1" ? .on : .off
    }
}

enum CPUThreadsMode: String, CaseIterable, Identifiable, Equatable {
    case multiCore = "g120"
    case oneCore = "one"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .multiCore: return "Multi-core"
        case .oneCore: return "One core (most stable)"
        }
    }

    static func from(envValue: String?) -> CPUThreadsMode {
        envValue == "one" ? .oneCore : .multiCore
    }
}

enum FaceButtonsMode: String, CaseIterable, Identifiable, Equatable {
    case xboxPlayStation = "1"
    case wiiU = "0"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .xboxPlayStation: return "Xbox / PlayStation"
        case .wiiU: return "Wii U"
        }
    }

    static func from(envValue: String?) -> FaceButtonsMode {
        envValue == "0" ? .wiiU : .xboxPlayStation
    }
}

enum SoundOutputMode: String, CaseIterable, Identifiable, Equatable {
    case stereo = "0"
    case dolbyDigital51 = "ac3"
    case pcm51 = "1"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .stereo: return "Stereo (recommended)"
        case .dolbyDigital51: return "Dolby Digital 5.1 (experimental)"
        case .pcm51: return "5.1 PCM (multichannel receiver)"
        }
    }

    static func from(envValue: String?) -> SoundOutputMode {
        switch envValue {
        case "ac3": return .dolbyDigital51
        case "1": return .pcm51
        default: return .stereo
        }
    }
}

struct LauncherSettings: Equatable {
    var graphicsPreset: GraphicsPreset = .native1080
    var filtering: TextureFiltering = .x2
    var reflections: ReflectionUpdates = .every2nd
    var resolution: MetalFXResolution = .quality
    var antiAliasing: AntiAliasingMode = .off
    var sharpening: SharpeningMode = .medium
    var pictureShape: PictureShape = .bars16x9
    var outputResolution: String = "native"
    var metalFXUpscale: Bool = false
    var frameRate: FrameRateMode = .true60
    var metalHUD: Bool = false
    var vsync: VSyncMode = .on
    var cpuThreads: CPUThreadsMode = .multiCore
    var faceButtons: FaceButtonsMode = .xboxPlayStation
    var analogTriggers: Bool = true
    var padMap: [String: String] = PadLayout.defaults(.xboxPlayStation)
    var soundOutput: SoundOutputMode = .stereo

    /// First-run settings: the preset this Mac's chip can hold.
    static var recommended: LauncherSettings {
        var s = LauncherSettings()
        s.pictureShape = PictureShape.forScreen
        MacChip.current.recommendedPreset.apply(to: &s)
        return s
    }

    static let managedKeys: Set<String> = [
        "NFS_CUBE_THROTTLE",
        "NFS_ANISO",
        "NFS_METALFX",
        "NFS_METALFX_PRESET",
        "TTT2_SCALE",
        "NFS_AA",
        "NFS_SHARPEN",
        "NFS_FILL",
        "NFS_ASPECT",
        "TTT2_FPS",
        "NFS_SMOOTH60",
        "NFS_GFX_PRESET",
        "NFS_VSYNC",
        "NFS_LOCK_SPLIT",
        "NFS_SWAP_AB",
        "NFS_ANALOG_TRIGGERS",
        "NFS_SURROUND",
        "NFS_METAL_HUD",
        "NFS_PAD_MAP",
        "NFS_METALFX_OUT",
    ]

    static func parse(from text: String) -> (LauncherSettings, [(String, String)]) {
        var values: [String: String] = [:]
        var extras: [(String, String)] = []
        var seenExtraKeys: Set<String> = []

        for rawLine in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let line = rawLine.replacingOccurrences(of: "\r", with: "")
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            guard let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let val = String(trimmed[trimmed.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if key.isEmpty { continue }

            if values[key] == nil {
                values[key] = val
            }
            if !managedKeys.contains(key), !seenExtraKeys.contains(key) {
                seenExtraKeys.insert(key)
                extras.append((key, val))
            }
        }

        var s = LauncherSettings.recommended
        s.filtering = .from(envValue: values["NFS_ANISO"])
        s.reflections = .from(envValue: values["NFS_CUBE_THROTTLE"])
        s.resolution = .from(preset: values["NFS_METALFX_PRESET"])
        s.antiAliasing = .from(envValue: values["NFS_AA"])
        s.sharpening = .from(envValue: values["NFS_SHARPEN"])
        s.pictureShape = .from(fill: values["NFS_FILL"], aspect: values["NFS_ASPECT"])
        s.metalFXUpscale = (values["NFS_METALFX"] != "0")
        s.outputResolution = OutputResolution.nearest(to: values["NFS_METALFX_OUT"] ?? "native", aspect: s.pictureShape.aspectValue)
        s.frameRate = .from(envValue: values["TTT2_FPS"], smooth: values["NFS_SMOOTH60"])
        s.metalHUD = (values["NFS_METAL_HUD"] == "1")
        s.vsync = .from(envValue: values["NFS_VSYNC"])
        s.cpuThreads = .from(envValue: values["NFS_LOCK_SPLIT"])
        s.faceButtons = .from(envValue: values["NFS_SWAP_AB"])
        s.analogTriggers = (values["NFS_ANALOG_TRIGGERS"] != "0")
        s.padMap = PadLayout.parse(values["NFS_PAD_MAP"], layout: s.faceButtons)
        s.soundOutput = .from(envValue: values["NFS_SURROUND"])
        let matched = GraphicsPreset.matching(s)
        s.graphicsPreset = values["NFS_GFX_PRESET"] == GraphicsPreset.custom.rawValue ? .custom : matched
        // One-time move from the 30 fps / Smooth 60 presets (High, Balanced, Performance) to native 60: the preset this
        // Mac's chip holds. Controls, sound and picture shape stay as they were.
        if let old = values["NFS_GFX_PRESET"], ["high", "balanced", "performance"].contains(old) {
            MacChip.current.recommendedPreset.apply(to: &s)
        }
        return (s, extras)
    }

    func serialize(extraLines: [(String, String)]) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm"
        let stamp = df.string(from: Date())

        var lines: [String] = [
            "# Written by NFS Most Wanted Launcher \(stamp). Delete this file for the defaults.",
            "NFS_GFX_PRESET=\(graphicsPreset.rawValue)",
            "NFS_CUBE_THROTTLE=\(reflections.rawValue)",
            "NFS_ANISO=\(filtering.rawValue)",
            "NFS_METALFX=\(metalFXUpscale ? "1" : "0")",
            "NFS_METALFX_PRESET=\(resolution.rawValue)",
            "TTT2_SCALE=\(resolution.scale)",
            "NFS_AA=\(antiAliasing.rawValue)",
            "NFS_SHARPEN=\(sharpening.rawValue)",
            "NFS_FILL=\(pictureShape.fillValue)",
            "NFS_ASPECT=\(pictureShape.aspectValue)",
            "NFS_METALFX_OUT=\(outputResolution)",
            "TTT2_FPS=\(frameRate.ttt2FPS)",
            "NFS_SMOOTH60=\(frameRate == .smooth60 ? "1" : "0")",
            "NFS_VSYNC=\(vsync.rawValue)",
            "NFS_LOCK_SPLIT=\(cpuThreads.rawValue)",
            "NFS_SWAP_AB=\(faceButtons.rawValue)",
            "NFS_ANALOG_TRIGGERS=\(analogTriggers ? "1" : "0")",
            "NFS_SURROUND=\(soundOutput.rawValue)",
            "NFS_METAL_HUD=\(metalHUD ? "1" : "0")",
            "NFS_PAD_MAP=\(PadLayout.serialize(padMap))",
        ]
        for (k, v) in extraLines {
            lines.append("\(k)=\(v)")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

// MARK: - Controls: controller buttons (NFS_PAD_MAP) and keyboard keys (~/.config/ttt2/keyboard.ini)

/// A physical gamepad button (SDL3 gamepad button name, by position) and what it is called on common pads.
struct PadButtonInfo: Identifiable {
    let sdl: String
    let label: String
    var id: String { sdl }
}

enum PadLayout {
    static let buttons: [PadButtonInfo] = [
        PadButtonInfo(sdl: "a", label: "Bottom (A / Cross)"),
        PadButtonInfo(sdl: "b", label: "Right (B / Circle)"),
        PadButtonInfo(sdl: "x", label: "Left (X / Square)"),
        PadButtonInfo(sdl: "y", label: "Top (Y / Triangle)"),
        PadButtonInfo(sdl: "leftshoulder", label: "LB / L1"),
        PadButtonInfo(sdl: "rightshoulder", label: "RB / R1"),
        PadButtonInfo(sdl: "back", label: "View / Share"),
        PadButtonInfo(sdl: "start", label: "Menu / Options"),
        PadButtonInfo(sdl: "guide", label: "Xbox / PS button"),
        PadButtonInfo(sdl: "leftstick", label: "Left stick click (L3)"),
        PadButtonInfo(sdl: "rightstick", label: "Right stick click (R3)"),
        PadButtonInfo(sdl: "dpup", label: "D-pad up"),
        PadButtonInfo(sdl: "dpdown", label: "D-pad down"),
        PadButtonInfo(sdl: "dpleft", label: "D-pad left"),
        PadButtonInfo(sdl: "dpright", label: "D-pad right"),
    ]

    /// Wii U inputs a button can send (runtime names, see host/window.cpp wiiu_input).
    static let wiiuInputs: [(String, String)] = [
        ("A", "A"), ("B", "B"), ("X", "X"), ("Y", "Y"), ("L", "L"), ("R", "R"),
        ("ZL", "ZL (brake / reverse)"), ("ZR", "ZR (accelerate)"),
        ("PLUS", "Plus (+)"), ("MINUS", "Minus (−)"), ("HOME", "Home"),
        ("UP", "D-pad up"), ("DOWN", "D-pad down"), ("LEFT", "D-pad left"), ("RIGHT", "D-pad right"),
        ("STICKL", "Left stick click"), ("STICKR", "Right stick click"), ("NONE", "Nothing"),
    ]

    static func defaults(_ layout: FaceButtonsMode) -> [String: String] {
        var m: [String: String] = [
            "leftshoulder": "L", "rightshoulder": "R", "back": "MINUS", "start": "PLUS", "guide": "HOME",
            "leftstick": "STICKL", "rightstick": "STICKR",
            "dpup": "UP", "dpdown": "DOWN", "dpleft": "LEFT", "dpright": "RIGHT",
        ]
        switch layout {
        case .xboxPlayStation: m["a"] = "A"; m["b"] = "B"; m["x"] = "X"; m["y"] = "Y"
        case .wiiU: m["a"] = "B"; m["b"] = "A"; m["x"] = "Y"; m["y"] = "X"
        }
        return m
    }

    static func parse(_ text: String?, layout: FaceButtonsMode) -> [String: String] {
        var m = defaults(layout)
        guard let text, !text.isEmpty else { return m }
        let valid = Set(wiiuInputs.map { $0.0 })
        for item in text.split(separator: ",") {
            let kv = item.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            if kv.count == 2, m[kv[0]] != nil, valid.contains(kv[1].uppercased()) { m[kv[0]] = kv[1].uppercased() }
        }
        return m
    }

    static func serialize(_ m: [String: String]) -> String {
        buttons.compactMap { b in m[b.sdl].map { "\(b.sdl)=\($0)" } }.joined(separator: ",")
    }
}

/// The game's keyboard inputs (runtime host/keymap.h kInputs: ids, order and default USB HID usages).
struct KeyInputInfo: Identifiable {
    let id: String
    let label: String
    let defaultKey: UInt16
}

enum KeyboardMap {
    static let inputs: [KeyInputInfo] = [
        KeyInputInfo(id: "stick_left", label: "Steer left (left stick)", defaultKey: 80),
        KeyInputInfo(id: "stick_right", label: "Steer right (left stick)", defaultKey: 79),
        KeyInputInfo(id: "stick_up", label: "Left stick up", defaultKey: 82),
        KeyInputInfo(id: "stick_down", label: "Left stick down", defaultKey: 81),
        KeyInputInfo(id: "zr", label: "ZR (accelerate)", defaultKey: 18),
        KeyInputInfo(id: "zl", label: "ZL (brake / reverse)", defaultKey: 24),
        KeyInputInfo(id: "face_right", label: "A (right)", defaultKey: 15),
        KeyInputInfo(id: "face_bottom", label: "B (bottom)", defaultKey: 14),
        KeyInputInfo(id: "face_top", label: "X (top)", defaultKey: 12),
        KeyInputInfo(id: "face_left", label: "Y (left)", defaultKey: 13),
        KeyInputInfo(id: "l", label: "L", defaultKey: 11),
        KeyInputInfo(id: "r", label: "R", defaultKey: 51),
        KeyInputInfo(id: "dpad_up", label: "D-pad up", defaultKey: 26),
        KeyInputInfo(id: "dpad_down", label: "D-pad down", defaultKey: 22),
        KeyInputInfo(id: "dpad_left", label: "D-pad left", defaultKey: 4),
        KeyInputInfo(id: "dpad_right", label: "D-pad right", defaultKey: 7),
        KeyInputInfo(id: "plus", label: "Plus (+)", defaultKey: 40),
        KeyInputInfo(id: "minus", label: "Minus (−)", defaultKey: 42),
        KeyInputInfo(id: "home", label: "Home", defaultKey: 74),
    ]

    /// Keys the game will not take: F11 (fullscreen), Escape (cancels picking), Command keys (the desktop's).
    static let reserved: Set<UInt16> = [68, 41, 227, 231]

    /// macOS virtual key code -> USB HID usage (what keyboard.ini stores).
    static let hidFromMac: [UInt16: UInt16] = [
        0: 4, 11: 5, 8: 6, 2: 7, 14: 8, 3: 9, 5: 10, 4: 11, 34: 12, 38: 13, 40: 14, 37: 15, 46: 16, 45: 17,
        31: 18, 35: 19, 12: 20, 15: 21, 1: 22, 17: 23, 32: 24, 9: 25, 13: 26, 7: 27, 16: 28, 6: 29,
        18: 30, 19: 31, 20: 32, 21: 33, 23: 34, 22: 35, 26: 36, 28: 37, 25: 38, 29: 39,
        36: 40, 53: 41, 51: 42, 48: 43, 49: 44, 27: 45, 24: 46, 33: 47, 30: 48, 42: 49, 41: 51, 39: 52,
        50: 53, 43: 54, 47: 55, 44: 56, 57: 57,
        122: 58, 120: 59, 99: 60, 118: 61, 96: 62, 97: 63, 98: 64, 100: 65, 101: 66, 109: 67, 103: 68, 111: 69,
        115: 74, 116: 75, 117: 76, 119: 77, 121: 78, 124: 79, 123: 80, 125: 81, 126: 82, 76: 88,
        59: 224, 56: 225, 58: 226, 55: 227, 62: 228, 60: 229, 61: 230, 54: 231,
    ]

    static func name(_ hid: UInt16) -> String {
        switch hid {
        case 4...29: return String(UnicodeScalar(UInt8(65 + hid - 4)))
        case 30...38: return String(hid - 29)
        case 39: return "0"
        case 40: return "Return"
        case 41: return "Escape"
        case 42: return "Delete"
        case 43: return "Tab"
        case 44: return "Space"
        case 45: return "-"
        case 46: return "="
        case 47: return "["
        case 48: return "]"
        case 49: return "\\"
        case 51: return ";"
        case 52: return "'"
        case 53: return "`"
        case 54: return ","
        case 55: return "."
        case 56: return "/"
        case 57: return "Caps Lock"
        case 58...69: return "F\(hid - 57)"
        case 74: return "Home"
        case 75: return "Page Up"
        case 76: return "Forward Delete"
        case 77: return "End"
        case 78: return "Page Down"
        case 79: return "→"
        case 80: return "←"
        case 81: return "↓"
        case 82: return "↑"
        case 88: return "Keypad Enter"
        case 224: return "Control"
        case 225: return "Shift"
        case 226: return "Option"
        case 228: return "Right Control"
        case 229: return "Right Shift"
        case 230: return "Right Option"
        default: return "Key \(hid)"
        }
    }

    static var fileURL: URL {
        let env = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"]
        let base = (env?.hasPrefix("/") == true) ? URL(fileURLWithPath: env!)
            : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("ttt2/keyboard.ini")
    }

    static func defaults() -> [String: UInt16] {
        Dictionary(uniqueKeysWithValues: inputs.map { ($0.id, $0.defaultKey) })
    }

    /// Reads keyboard.ini; lines the launcher cannot show (key names instead of numbers) keep the default here.
    static func load() -> [String: UInt16] {
        var m = defaults()
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return m }
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.split(separator: "#", maxSplits: 1).first.map(String.init) ?? ""
            let kv = line.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            if kv.count == 2, m[kv[0]] != nil, let v = UInt16(kv[1]) { m[kv[0]] = v }
        }
        return m
    }

    static func save(_ m: [String: UInt16]) throws {
        var lines = ["# Written by the NFS Most Wanted launcher: input = USB HID key code (the key's name after #)."]
        for i in inputs { if let k = m[i.id] { lines.append("\(i.id) = \(k)  # \(name(k))") } }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try BundleHelper.atomicWrite(lines.joined(separator: "\n") + "\n", to: fileURL)
    }
}

// MARK: - Repo & Bundle Helpers (non-actor, Sendable-safe)

struct RepoCandidate: Sendable {
    let source: String
    let url: URL
}

struct LaunchFailure: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let subtitle: String
    let logTail: String
    let logURL: URL?
    var report: CrashReport? = nil
}

/// A crash report with only what helps fix the game: Mac model, macOS, RAM, versions, graphics settings and the end of
/// the game log. User name, computer name, folders, network addresses and e-mail addresses are removed. The player
/// sees the exact file ("See exactly what will be sent") and posts it themselves as a GitHub issue.
struct CrashReport: Sendable {
    let fileURL: URL
    let summary: String

    static let issuesURL = "https://github.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen/issues/new"

    static func scrub(_ text: String) -> String {
        var t = text
        let home = NSHomeDirectory()
        if !home.isEmpty { t = t.replacingOccurrences(of: home, with: "~") }
        t = t.replacingOccurrences(of: #"/Users/[^/\s]+"#, with: "~", options: .regularExpression)
        for name in [NSUserName(), NSFullUserName(), ProcessInfo.processInfo.hostName, Host.current().localizedName ?? ""]
        where name.count >= 3 {
            t = t.replacingOccurrences(of: name, with: "<removed>", options: .caseInsensitive)
        }
        let patterns = [
            #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#,                       // e-mail
            #"\b(?:\d{1,3}\.){3}\d{1,3}\b"#,                                          // IPv4
            #"\b(?:[0-9A-Fa-f]{1,4}:){3,7}[0-9A-Fa-f]{1,4}\b"#,                         // IPv6
            #"\b(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b"#,                               // MAC address
            #"\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b"#, // UUID
        ]
        for pat in patterns { t = t.replacingOccurrences(of: pat, with: "<removed>", options: .regularExpression) }
        // Device names often carry the owner's name ("Name's AirPods"): keep only the line's label.
        t = t.replacingOccurrences(of: #"(?m)^(ttt2: audio: ).*$"#, with: "$1<removed>", options: .regularExpression)
        t = t.replacingOccurrences(of: #"[A-Za-z0-9 ._-]+['’]s (AirPods|iPhone|iPad|Mac|MacBook|Keyboard|Mouse|Trackpad|Headphones|Speaker)[^\n]*"#,
                                   with: "<removed>", options: .regularExpression)
        return t
    }

    static func make(reason: String, logURL: URL, settingsURL: URL?, repoRoot: URL?) -> CrashReport? {
        let chip = MacChip.current
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let ram = ProcessInfo.processInfo.physicalMemory / (1 << 30)
        let app = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "?"
        var runtime = "?"
        if let r = repoRoot, let c = try? String(contentsOf: r.appendingPathComponent("tools/wiiu/runtime_commit.txt"), encoding: .utf8) {
            runtime = String(c.trimmingCharacters(in: .whitespacesAndNewlines).prefix(12))
        }
        var settings = ""
        if let u = settingsURL, let text = try? String(contentsOf: u, encoding: .utf8) {
            settings = text.split(whereSeparator: \.isNewline)
                .filter { $0.hasPrefix("NFS_") || $0.hasPrefix("TTT2_") }
                .filter { !$0.contains("_DIR=") && !$0.contains("_PAD_MAP=") }
                .joined(separator: "\n")
        }
        let log = BundleHelper.tailLog(at: logURL, maxLines: 200)
        let summary = """
        **What happened:** \(reason)
        **Mac:** \(chip.summary), \(ram) GB RAM
        **macOS:** \(os)
        **Launcher:** \(app), runtime \(runtime)
        """
        let body = scrub("""
        NFS Most Wanted U (Zen) crash report
        \(summary.replacingOccurrences(of: "**", with: ""))

        --- Game settings ---
        \(settings)

        --- Last 200 lines of the game log ---
        \(log)
        """)
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NFS Most Wanted")
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "yyyyMMdd-HHmmss"
        let url = dir.appendingPathComponent("crash-report-\(df.string(from: Date())).txt")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(body.utf8).write(to: url)
        } catch { return nil }
        return CrashReport(fileURL: url, summary: scrub(summary))
    }

    /// Copies the report to the clipboard and opens a pre-filled GitHub issue; the player reviews and submits it.
    func send() {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("```\n\(text)\n```", forType: .string)
        let body = """
        \(summary)

        **What I was doing:** (menu, driving, a race, a cutscene...)

        **Crash report:** it is in your clipboard. Click here and press Cmd+V to paste it.
        """
        var c = URLComponents(string: CrashReport.issuesURL)!
        c.queryItems = [URLQueryItem(name: "title", value: "Crash report"), URLQueryItem(name: "body", value: body)]
        if let u = c.url { NSWorkspace.shared.open(u) }
    }
}

enum BundleHelper {
    static func resolveRepoRoot(bundleURL: URL) -> (root: URL?, checked: [RepoCandidate]) {
        let fm = FileManager.default
        var candidates: [RepoCandidate] = []

        if let envRoot = ProcessInfo.processInfo.environment["NFS_REPO_ROOT"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envRoot.isEmpty
        {
            let expanded = (envRoot as NSString).expandingTildeInPath
            candidates.append(RepoCandidate(source: "NFS_REPO_ROOT", url: URL(fileURLWithPath: expanded)))
        }

        let bakedURL = bundleURL
            .appendingPathComponent("Contents/Resources/repo_root.txt")
        if let raw = try? String(contentsOf: bakedURL, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let expanded = (trimmed as NSString).expandingTildeInPath
                candidates.append(RepoCandidate(source: "App bundle (repo_root.txt)", url: URL(fileURLWithPath: expanded)))
            }
        }

        let homeDefault = fm.homeDirectoryForCurrentUser.appendingPathComponent("nfsmw2012-recomp")
        candidates.append(RepoCandidate(source: "Default (~/nfsmw2012-recomp)", url: homeDefault))

        for c in candidates {
            var isDir: ObjCBool = false
            let gw = c.url.appendingPathComponent("game_wiiu").path
            if fm.fileExists(atPath: gw, isDirectory: &isDir), isDir.boolValue {
                return (c.url, candidates)
            }
        }
        return (nil, candidates)
    }

    static func atomicWrite(_ text: String, to destination: URL) throws {
        let fm = FileManager.default
        let dir = destination.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let tmp = dir.appendingPathComponent(".\(destination.lastPathComponent).tmp.\(ProcessInfo.processInfo.processIdentifier)")
        guard let data = text.data(using: .utf8) else {
            throw NSError(domain: "NFSLauncher", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode settings as UTF-8."])
        }
        try data.write(to: tmp, options: [])
        if Darwin.rename(tmp.path, destination.path) != 0 {
            let err = errno
            try? fm.removeItem(at: tmp)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(err), userInfo: [
                NSLocalizedDescriptionKey: "Could not replace \(destination.lastPathComponent) (errno \(err))."
            ])
        }
    }

    /// Refreshes `<bundle>/Contents/MacOS/ttt2` from `<root>/tools/wiiu/tekken/<build>/ttt2` when the source stamp changed.
    /// Returns a note string to append to `play.log` (or nil if already up to date).
    static func refreshBundledTTT2(repoRoot: URL, bundleURL: URL, buildDir: String) -> (binURL: URL?, note: String?) {
        let fm = FileManager.default
        let srcURL = repoRoot
            .appendingPathComponent("tools/wiiu/tekken")
            .appendingPathComponent(buildDir)
            .appendingPathComponent("ttt2")
        let dstURL = bundleURL.appendingPathComponent("Contents/MacOS/ttt2")
        let stampURL = bundleURL.appendingPathComponent("Contents/Resources/ttt2.src-stamp")

        let hasSrc = fm.isExecutableFile(atPath: srcURL.path)
        let hasDst = fm.isExecutableFile(atPath: dstURL.path)

        guard hasSrc else {
            return (hasDst ? dstURL : nil, hasDst ? nil : "Warning: ttt2 binary not found at \(srcURL.path)")
        }

        // Match mac/make_app.sh & build.sh stamp format: `stat -f '%m %z'` (BSD stat uses lstat by default).
        var st = stat()
        guard Darwin.lstat(srcURL.path, &st) == 0 else {
            return (hasDst ? dstURL : srcURL, "Warning: could not stat \(srcURL.path)")
        }
        let srcStamp = "\(st.st_mtimespec.tv_sec) \(st.st_size) \(srcURL.path)"
        let existingStamp = (try? String(contentsOf: stampURL, encoding: .utf8)) ?? ""

        if hasDst && existingStamp == srcStamp {
            return (dstURL, nil)
        }

        do {
            try fm.createDirectory(at: dstURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Unlink first so Apple Silicon does not SIGKILL with a stale vnode code signature.
            if fm.fileExists(atPath: dstURL.path) {
                try fm.removeItem(at: dstURL)
            }

            // Try APFS CoW clone (`cp -c`), fall back to regular copy.
            let cpOK = runTool("/bin/cp", args: ["-c", srcURL.path, dstURL.path])
            if !cpOK {
                try fm.copyItem(at: srcURL, to: dstURL)
            }
            _ = Darwin.chmod(dstURL.path, 0o755)
            _ = runTool("/usr/bin/codesign", args: ["--force", "--sign", "-", dstURL.path])

            try fm.createDirectory(at: stampURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try srcStamp.write(to: stampURL, atomically: true, encoding: .utf8)
            return (dstURL, "Refreshed bundled ttt2 from \(srcURL.path)")
        } catch {
            let fallback = fm.isExecutableFile(atPath: dstURL.path) ? dstURL : srcURL
            return (fallback, "Warning: could not refresh bundled ttt2 (\(error.localizedDescription)); using \(fallback.path)")
        }
    }

    static func tailLog(at url: URL, maxLines: Int = 15) -> String {
        guard let data = try? Data(contentsOf: url), !data.isEmpty else {
            return "(play.log is empty)"
        }
        let text = String(decoding: data, as: UTF8.self)
        let lines = text
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.replacingOccurrences(of: "\r", with: "") }
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if lines.isEmpty { return "(play.log is empty)" }
        return lines.suffix(maxLines).joined(separator: "\n")
    }

    static func isBundledGameRunning(bundleURL: URL) -> Bool {
        let binPath = bundleURL.appendingPathComponent("Contents/MacOS/ttt2").path
        return runTool("/usr/bin/pgrep", args: ["-f", binPath])
    }

    private static func runTool(_ path: String, args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus == 0
        } catch {
            return false
        }
    }
}

// MARK: - View Model

@MainActor
final class LauncherModel: ObservableObject {
    @Published var repoRoot: URL?
    @Published var checkedCandidates: [RepoCandidate] = []
    @Published var settings: LauncherSettings = .recommended {
        didSet {
            guard !isLoading, settings != oldValue else { return }
            saveSettings()
        }
    }
    @Published var isRunning = false
    @Published var isPreparing = false
    @Published var statusNote: String = ""
    @Published var launchError: LaunchFailure?
    @Published var keys: [String: UInt16] = KeyboardMap.load()
    @Published var capturingKey: String?
    @Published var controllers: [String] = []
    // Window state (here, not @State in the view: @State needs Xcode's SwiftUI macro plugin on macOS 27, so the
    // launcher would not build with only the Command Line Tools).
    @Published var showAdvanced = false
    @Published var showAdvancedGraphics = false
    @Published var showPadMap = false
    @Published var showKeyMap = false
    @Published var confirmNewGame = false
    // Updates: the newest release on GitHub vs this folder's (git) version. Checked once at start, in the background.
    @Published var updateSummary: String?
    /// "What's new" for the waiting update: WHATS_NEW.md from GitHub (written for every release), else the commit titles.
    @Published var updateNotes: String = ""
    @Published var showWhatsNew = false
    @Published var confirmUpdate = false
    @Published var isCheckingForUpdate = false

    private var isLoading = false
    private var keyMonitor: Any?
    private var controllerObservers: [NSObjectProtocol] = []
    private var preservedExtras: [(String, String)] = []
    private var runningProcess: Process?
    private var activeLogHandle: FileHandle?

    init() {
        reloadRepo()
        refreshControllers()
        for name in [NSNotification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            controllerObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshControllers() }
            })
        }
        GCController.startWirelessControllerDiscovery {}
    }

    func refreshControllers() {
        controllers = GCController.controllers().map { $0.vendorName ?? "Controller" }
    }

    /// Picks the face-button layout: also resets the controller buttons to that layout.
    func setFaceButtons(_ mode: FaceButtonsMode) {
        var s = settings
        s.faceButtons = mode
        s.padMap = PadLayout.defaults(mode)
        settings = s
    }

    func startKeyCapture(_ id: String) {
        stopKeyCapture()
        capturingKey = id
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self else { return event }
            let isDown: Bool
            if event.type == .flagsChanged {
                let flag: NSEvent.ModifierFlags
                switch event.keyCode {
                case 56, 60: flag = .shift
                case 59, 62: flag = .control
                case 58, 61: flag = .option
                default: return nil
                }
                isDown = event.modifierFlags.contains(flag)
            } else {
                isDown = true
            }
            if !isDown { return nil }
            if event.keyCode == 53 { self.stopKeyCapture(); return nil } // Escape cancels
            if let hid = KeyboardMap.hidFromMac[event.keyCode], !KeyboardMap.reserved.contains(hid) {
                self.assignKey(hid, to: id)
                self.stopKeyCapture()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    func stopKeyCapture() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil
        capturingKey = nil
    }

    /// A key already used by another input moves there (the two swap), so no key does two things.
    func assignKey(_ hid: UInt16, to id: String) {
        var m = keys
        if let other = m.first(where: { $0.key != id && $0.value == hid })?.key, let old = m[id] { m[other] = old }
        m[id] = hid
        keys = m
        saveKeys()
    }

    func resetKeys() {
        keys = KeyboardMap.defaults()
        saveKeys()
    }

    func saveKeys() {
        do {
            try KeyboardMap.save(keys)
            statusNote = "Keys saved"
        } catch {
            statusNote = "Save failed"
        }
    }

    var envFileURL: URL? {
        repoRoot?.appendingPathComponent("game_wiiu/settings.env")
    }

    var runScriptURL: URL? {
        repoRoot?.appendingPathComponent("mac/run_wiiu.sh")
    }

    var logFileURL: URL? {
        repoRoot?.appendingPathComponent("game_wiiu/logs/play.log")
    }

    func reloadRepo() {
        let bundleURL = Bundle.main.bundleURL
        let resolved = BundleHelper.resolveRepoRoot(bundleURL: bundleURL)
        repoRoot = resolved.root
        checkedCandidates = resolved.checked
        if resolved.root != nil {
            loadSettings()
            checkForUpdate()
        }
    }

    // MARK: Updates

    /// Runs git in the repository and returns its trimmed output (nil on failure or after `timeout` seconds).
    nonisolated static func git(_ root: URL, _ args: [String], timeout: TimeInterval = 30) -> String? {
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/git") else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", root.path] + args
        p.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT": "0"]) { _, b in b }
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(timeout)
        while p.isRunning && Date() < deadline { usleep(100_000) }
        if p.isRunning { p.terminate(); return nil }
        guard p.terminationStatus == 0 else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Files that change nothing for a player (docs, notes, the installer, the updater itself, which is always taken
    /// from GitHub): a release that only touches these is not offered as an update.
    nonisolated static let updatePaths = [".", ":(exclude)*.md", ":(exclude)LICENSE", ":(exclude)LICENSES",
                                          ":(exclude)docs", ":(exclude).github", ":(exclude).gitignore",
                                          ":(exclude).gitattributes", ":(exclude).recomp.json", ":(exclude)tools/installer",
                                          ":(exclude)tools/release", ":(exclude)quick-install.sh",
                                          ":(exclude)Install.command", ":(exclude)mac/update.sh"]

    nonisolated static let updateURL = ProcessInfo.processInfo.environment["NFS_REPO_URL"]
        ?? "https://github.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen.git"

    /// RecompLauncher keeps the app inside the project folder and brings new versions itself.
    var isManaged: Bool {
        if ProcessInfo.processInfo.environment["RECOMPLAUNCHER"] == "1" { return true }
        guard let root = repoRoot else { return false }
        return Bundle.main.bundleURL.deletingLastPathComponent().resolvingSymlinksInPath().path == root.resolvingSymlinksInPath().path
    }

    enum UpdateAnswer { case failed, current, newer }

    /// Gets the newest version into FETCH_HEAD and compares. `git` = the git options for this folder.
    nonisolated static func compare(_ root: URL) -> (answer: UpdateAnswer, git: [String]) {
        // An update that stopped halfway: the files are new already, the app is not.
        func date(_ url: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date }
        let started = date(root.appendingPathComponent("game_wiiu/update_unfinished"))
        let built = date(Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/ttt2"))
        let unfinished = started.map { $0 > (built ?? .distantPast) } ?? false
        if FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path) {
            guard git(root, ["fetch", "-q", "origin", "main"], timeout: 45) != nil,
                  let countText = git(root, ["rev-list", "--count", "HEAD..FETCH_HEAD"]), let count = Int(countText),
                  let changed = git(root, ["diff", "--name-only", "HEAD", "FETCH_HEAD", "--"] + updatePaths) else { return (.failed, []) }
            return (unfinished || (count > 0 && !changed.isEmpty) ? .newer : .current, [])
        }
        // From the ZIP: there is no git folder, so the files themselves are compared with the newest ones.
        let options = ["--git-dir=" + root.appendingPathComponent("game_wiiu/update.git").path, "--work-tree=" + root.path,
                       "-c", "core.fileMode=false", "-c", "core.autocrlf=false"]
        guard git(root, options + ["init", "-q"]) != nil,
              git(root, options + ["fetch", "-q", "--depth", "1", updateURL, "main"], timeout: 60) != nil,
              git(root, options + ["read-tree", "FETCH_HEAD"]) != nil,
              let changed = git(root, options + ["diff", "--name-only", "--"] + updatePaths) else { return (.failed, options) }
        return (unfinished || !changed.isEmpty ? .newer : .current, options)
    }

    func checkForUpdate(asked: Bool = false) {
        guard let root = repoRoot, !isManaged, !isCheckingForUpdate else { return }
        isCheckingForUpdate = true
        Task.detached(priority: .utility) {
            let (answer, options) = LauncherModel.compare(root)
            guard answer == .newer else {
                await MainActor.run {
                    self.isCheckingForUpdate = false
                    if asked { self.statusNote = answer == .current ? "You have the newest version" : "GitHub could not be reached" }
                }
                return
            }
            let subject = LauncherModel.git(root, options + ["log", "-1", "--format=%s", "FETCH_HEAD"]) ?? ""
            let notes = LauncherModel.git(root, options + ["show", "FETCH_HEAD:WHATS_NEW.md"]) ?? ""
            let newest = LauncherModel.git(root, options + ["log", "-1", "--format=%H", "FETCH_HEAD", "--"]
                                           + LauncherModel.updatePaths) ?? ""
            let seenKey = "whatsNewSeen"
            let firstTime = UserDefaults.standard.string(forKey: seenKey) != newest
            await MainActor.run {
                self.isCheckingForUpdate = false
                self.updateSummary = WhatsNew.title(notes) ?? subject
                self.updateNotes = notes
                if asked || (firstTime && !newest.isEmpty) {
                    UserDefaults.standard.set(newest, forKey: seenKey)
                    self.showWhatsNew = true
                }
            }
        }
    }

    /// Opens Terminal on mac/update.sh (progress stays visible; the app is rebuilt, so the launcher quits).
    func startUpdate() {
        guard let root = repoRoot, !isRunning, !isPreparing else { return }
        if BundleHelper.isBundledGameRunning(bundleURL: Bundle.main.bundleURL) {
            statusNote = "Quit the game first"
            return
        }
        let quote: (String) -> String = { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        // The newest mac/update.sh from GitHub (so a fix to the updater reaches everyone), else the local copy.
        let r = quote(root.path)
        let fromZip = !FileManager.default.fileExists(atPath: root.appendingPathComponent(".git").path)
        let git = "git -C " + r + (fromZip ? " --git-dir=" + quote(root.appendingPathComponent("game_wiiu/update.git").path) : "")
        let script = "#!/bin/bash\nclear\nexport NFS_REPO_URL=" + quote(Self.updateURL) + "\nU=\"${TMPDIR:-/tmp}/nfs-update.sh\"\n"
            + git + " fetch -q " + (fromZip ? "--depth 1 " + quote(Self.updateURL) : "origin") + " main && " + git + " show FETCH_HEAD:mac/update.sh > \"$U\" "
            + "|| cp " + quote(root.appendingPathComponent("mac/update.sh").path) + " \"$U\"\n"
            + "ZEN_ROOT=" + r + " bash \"$U\" " + quote(Bundle.main.bundleURL.path) + "\n"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("NFS Most Wanted Update.command")
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        } catch {
            statusNote = "Could not start the update"
            return
        }
        NSWorkspace.shared.open(url)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { NSApp.terminate(nil) }
    }

    func loadSettings() {
        guard let url = envFileURL else { return }
        isLoading = true
        defer { isLoading = false }

        if let text = try? String(contentsOf: url, encoding: .utf8) {
            let (parsed, extras) = LauncherSettings.parse(from: text)
            settings = parsed
            preservedExtras = extras
        } else {
            settings = .recommended
            preservedExtras = []
        }
        statusNote = ""
    }

    @discardableResult
    func saveSettings() -> Bool {
        guard let url = envFileURL else { return false }
        let body = settings.serialize(extraLines: preservedExtras)
        do {
            try BundleHelper.atomicWrite(body, to: url)
            statusNote = "Saved"
            return true
        } catch {
            statusNote = "Save failed"
            launchError = LaunchFailure(
                title: "Could not save settings",
                subtitle: error.localizedDescription,
                logTail: "File: \(url.path)",
                logURL: nil
            )
            return false
        }
    }

    func restoreRecommended() {
        preservedExtras = []
        isLoading = true
        settings = .recommended
        isLoading = false
        if saveSettings() {
            statusNote = "Recommended restored"
        }
    }

    // MARK: Saved game (game_wiiu/save). The game has no menu entry to wipe or swap its progress, so the
    // launcher does it: backups are plain copies in ~/Documents/NFS Most Wanted Saves/<date time>/.

    var saveFolderURL: URL? { repoRoot?.appendingPathComponent("game_wiiu/save") }

    var backupsFolderURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NFS Most Wanted Saves")
    }

    /// Refuses while the game runs (it writes the save folder).
    private func saveActionAllowed(_ what: String) -> Bool {
        guard !isRunning, !isPreparing, repoRoot != nil else { return false }
        if BundleHelper.isBundledGameRunning(bundleURL: Bundle.main.bundleURL) {
            launchError = LaunchFailure(
                title: "Game is running",
                subtitle: "Close the game before you \(what).",
                logTail: "",
                logURL: nil
            )
            return false
        }
        return true
    }

    private func saveFailure(_ title: String, _ error: Error) {
        launchError = LaunchFailure(title: title, subtitle: error.localizedDescription, logTail: "", logURL: nil)
    }

    /// Copies the save folder to a new dated backup. Returns false (nothing to back up or a failure).
    @discardableResult
    private func copySaveToBackup(suffix: String = "") throws -> URL? {
        guard let save = saveFolderURL else { return nil }
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: save.path, isDirectory: &isDir), isDir.boolValue,
              let items = try? fm.contentsOfDirectory(atPath: save.path), !items.isEmpty else { return nil }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH.mm.ss"
        try fm.createDirectory(at: backupsFolderURL, withIntermediateDirectories: true)
        let dest = backupsFolderURL.appendingPathComponent(df.string(from: Date()) + suffix)
        try fm.copyItem(at: save, to: dest)
        return dest
    }

    func backUpSave() {
        guard saveActionAllowed("back up the saved game") else { return }
        do {
            if let dest = try copySaveToBackup() {
                statusNote = "Saved game backed up (\(dest.lastPathComponent))"
            } else {
                statusNote = "No saved game yet"
            }
        } catch {
            saveFailure("Could not back up the saved game", error)
        }
    }

    func restoreSave() {
        guard saveActionAllowed("restore a saved game"), let save = saveFolderURL else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: backupsFolderURL, withIntermediateDirectories: true)
        let panel = NSOpenPanel()
        panel.title = "Restore a saved game"
        panel.message = "Pick a backup folder. Your current progress is backed up first."
        panel.prompt = "Restore"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = backupsFolderURL
        guard panel.runModal() == .OK, let chosen = panel.url else { return }
        // A backup holds the save folder's contents (the "80000001" and "common" folders).
        let entries = (try? fm.contentsOfDirectory(atPath: chosen.path)) ?? []
        guard entries.contains(where: { $0 == "common" || $0.hasPrefix("8000") }) else {
            launchError = LaunchFailure(
                title: "Not a saved-game backup",
                subtitle: "That folder does not look like one made by \"Back up now\".",
                logTail: chosen.path,
                logURL: nil
            )
            return
        }
        do {
            try copySaveToBackup(suffix: " (before restore)")
            if fm.fileExists(atPath: save.path) { try fm.removeItem(at: save) }
            try fm.copyItem(at: chosen, to: save)
            statusNote = "Restored \(chosen.lastPathComponent)"
        } catch {
            saveFailure("Could not restore the saved game", error)
        }
    }

    func showBackups() {
        try? FileManager.default.createDirectory(at: backupsFolderURL, withIntermediateDirectories: true)
        NSWorkspace.shared.open(backupsFolderURL)
    }

    /// "New game": back up the current progress, clear it, then start the game.
    func startNewGame() {
        guard saveActionAllowed("start a new game"), let save = saveFolderURL else { return }
        do {
            try copySaveToBackup(suffix: " (before new game)")
            if FileManager.default.fileExists(atPath: save.path) {
                try FileManager.default.removeItem(at: save)
            }
        } catch {
            saveFailure("Could not clear the saved game", error)
            return
        }
        play()
    }

    func play() {
        guard !isRunning, !isPreparing else { return }
        guard let root = repoRoot, let scriptURL = runScriptURL, let logURL = logFileURL else { return }

        guard saveSettings() else { return }

        guard FileManager.default.fileExists(atPath: scriptURL.path) else {
            launchError = LaunchFailure(
                title: "Launch script missing",
                subtitle: "Could not find mac/run_wiiu.sh in the repository.",
                logTail: "Expected: \(scriptURL.path)",
                logURL: nil
            )
            return
        }

        isPreparing = true
        statusNote = "Preparing..."

        let bundleURL = Bundle.main.bundleURL
        let rawBuild = ProcessInfo.processInfo.environment["NFS_BUILD"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBuildDir = rawBuild.flatMap { $0.isEmpty ? nil : $0 } ?? "build-mac"

        Task {
            let alreadyRunning = await Task.detached(priority: .userInitiated) {
                BundleHelper.isBundledGameRunning(bundleURL: bundleURL)
            }.value
            if alreadyRunning {
                self.isPreparing = false
                self.statusNote = ""
                self.launchError = LaunchFailure(
                    title: "Game already running",
                    subtitle: "NFS Most Wanted is already running from this app bundle.",
                    logTail: "Close the running game before starting another session (prevents save corruption and binary refresh races).",
                    logURL: logURL
                )
                return
            }

            let refreshResult = await Task.detached(priority: .userInitiated) {
                BundleHelper.refreshBundledTTT2(repoRoot: root, bundleURL: bundleURL, buildDir: resolvedBuildDir)
            }.value

            self.isPreparing = false
            self.startGameProcess(
                repoRoot: root,
                scriptURL: scriptURL,
                logURL: logURL,
                bundledTTT2: refreshResult.binURL,
                refreshNote: refreshResult.note
            )
        }
    }

    private func startGameProcess(
        repoRoot: URL,
        scriptURL: URL,
        logURL: URL,
        bundledTTT2: URL?,
        refreshNote: String?
    ) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy-MM-dd HH:mm:ss"
            var header = "=== NFS Most Wanted.app launch \(df.string(from: Date())) ===\n"
            if let note = refreshNote {
                header += "[launcher] \(note)\n"
            }
            try Data(header.utf8).write(to: logURL, options: [])

            let handle = try FileHandle(forWritingTo: logURL)
            _ = try handle.seekToEnd()
            activeLogHandle = handle

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            proc.arguments = [scriptURL.path]
            proc.currentDirectoryURL = repoRoot
            proc.standardInput = FileHandle.nullDevice
            proc.standardOutput = handle
            proc.standardError = handle

            var env = ProcessInfo.processInfo.environment
            if let ttt2 = bundledTTT2 {
                env["NFS_TTT2_BIN"] = ttt2.path
            }
            if env["SDL_VIDEO_MAC_FULLSCREEN_SPACES"] == nil {
                env["SDL_VIDEO_MAC_FULLSCREEN_SPACES"] = "1"
            }
            proc.environment = env

            proc.terminationHandler = { [weak self] finished in
                let status = finished.terminationStatus
                let signaled = (finished.terminationReason == .uncaughtSignal)
                Task { @MainActor [weak self] in
                    self?.handleProcessExit(status: status, signaled: signaled, logURL: logURL)
                }
            }

            try proc.run()
            runningProcess = proc
            isRunning = true
            statusNote = "Game running..."
            NSApplication.shared.hide(nil)
        } catch {
            try? activeLogHandle?.close()
            activeLogHandle = nil
            isRunning = false
            statusNote = ""
            launchError = LaunchFailure(
                title: "Failed to start game",
                subtitle: error.localizedDescription,
                logTail: BundleHelper.tailLog(at: logURL, maxLines: 15),
                logURL: logURL
            )
        }
    }

    private func handleProcessExit(status: Int32, signaled: Bool, logURL: URL) {
        try? activeLogHandle?.close()
        activeLogHandle = nil
        runningProcess = nil
        isRunning = false
        statusNote = ""

        NSApplication.shared.unhide(nil)
        if #available(macOS 14.0, *) {
            NSApplication.shared.activate()
        } else {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        NSApplication.shared.windows.first?.makeKeyAndOrderFront(nil)

        if status != 0 || signaled {
            let reasonText = signaled
                ? "The game terminated by signal \(status)."
                : "The game exited with status \(status)."
            launchError = LaunchFailure(
                title: "Game exited unexpectedly",
                subtitle: reasonText,
                logTail: BundleHelper.tailLog(at: logURL, maxLines: 15),
                logURL: logURL,
                report: CrashReport.make(reason: reasonText, logURL: logURL, settingsURL: envFileURL, repoRoot: repoRoot)
            )
        }
    }
}

// MARK: - Views

/// Colour theme from the game's cover: Most Wanted red on white and black.
private let accentOrange = Color(red: 0.82, green: 0.10, blue: 0.14)
private let coverRedDark = Color(red: 0.55, green: 0.04, blue: 0.07)

/// One settings row, System Settings style: label on the left, control on the right, explanation on hover.
struct SettingRow<Control: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let control: () -> Control

    var body: some View {
        LabeledContent {
            control()
        } label: {
            HStack(spacing: 5) {
                Text(title)
                InfoBadge(text: subtitle)
            }
        }
    }
}

/// The (?) badge's own state. An ObservableObject, not @State: @State needs Xcode's SwiftUI
/// macro plugin on macOS 27, and the launcher must build with the Command Line Tools alone.
final class InfoBadgeState: ObservableObject {
    @Published var shown = false
    @Published var hovering = false
}

/// A small (?) next to a setting: hover (or click) shows what the option does.
struct InfoBadge: View {
    let text: String
    @StateObject private var state = InfoBadgeState()

    var body: some View {
        Image(systemName: "questionmark.circle")
            .font(.system(size: 12))
            .foregroundStyle(state.hovering ? .primary : .secondary)
            .contentShape(Rectangle())
            .onHover { inside in
                state.hovering = inside
                state.shown = inside
            }
            .onTapGesture { state.shown.toggle() }
            .popover(isPresented: $state.shown, arrowEdge: .bottom) {
                Text(text)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 260, alignment: .leading)
                    .padding(12)
            }
            .accessibilityLabel(text)
    }
}

/// WHATS_NEW.md: a "# Title" line, then "- " bullet lines (plain text, kept short).
enum WhatsNew {
    static func title(_ md: String) -> String? {
        md.split(separator: "\n").first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)) }
    }
    static func bullets(_ md: String) -> [String] {
        md.split(separator: "\n").compactMap { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            for p in ["- ", "* ", "\u{2022} "] where t.hasPrefix(p) { return String(t.dropFirst(p.count)) }
            return nil
        }
    }
}

struct WhatsNewSheet: View {
    let notes: String
    let busy: Bool
    let onUpdate: () -> Void
    let onLater: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(accentOrange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Update available")
                        .font(.title3.weight(.semibold))
                    Text(WhatsNew.title(notes) ?? "What\u{2019}s new")
                        .foregroundStyle(.secondary)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    let items = WhatsNew.bullets(notes)
                    if items.isEmpty {
                        Text(notes.isEmpty ? "Fixes and improvements." : notes)
                    } else {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Circle().fill(accentOrange).frame(width: 6, height: 6)
                                Text(item).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 260)
            HStack {
                Spacer()
                Button("Later", action: onLater)
                    .keyboardShortcut(.cancelAction)
                Button("Update\u{2026}", action: onUpdate)
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy)
            }
        }
        .padding(20)
        .frame(width: 440)
        .tint(accentOrange)
    }
}

struct ContentView: View {
    @StateObject private var model = LauncherModel()

    var body: some View {
        Group {
            if model.repoRoot != nil {
                launcherBody
            } else {
                missingRepoView
            }
        }
        .tint(accentOrange)
        .frame(minWidth: 520, idealWidth: 560, maxWidth: 640, minHeight: 620, idealHeight: 700, maxHeight: 820)
        .sheet(item: $model.launchError) { failure in
            LaunchErrorSheet(failure: failure)
        }
        .onAppear { snapshotIfAsked() }
        .sheet(isPresented: $model.showWhatsNew) {
            WhatsNewSheet(notes: model.updateNotes, busy: model.isRunning || model.isPreparing) {
                model.showWhatsNew = false
                model.confirmUpdate = true
            } onLater: {
                model.showWhatsNew = false
            }
        }
    }

    /// Design check: NFS_LAUNCHER_SNAPSHOT=<folder> writes the window as PNGs (collapsed, then Advanced graphics open) and quits.
    private func snapshotIfAsked() {
        guard let dir = ProcessInfo.processInfo.environment["NFS_LAUNCHER_SNAPSHOT"] else { return }
        func shot(_ name: String) {
            let main = NSApp.windows.first(where: { $0.isVisible && $0.sheetParent == nil })
            guard let view = (main?.attachedSheet ?? main)?.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        if let path = ProcessInfo.processInfo.environment["NFS_LAUNCHER_WHATSNEW"],
           let md = try? String(contentsOfFile: path, encoding: .utf8) {
            model.updateNotes = md
            model.updateSummary = WhatsNew.title(md)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.showWhatsNew = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { shot("whatsnew.png"); NSApp.terminate(nil) }
            return
        }
        // NFS_LAUNCHER_SNAPSHOT_UPDATE=1: looks for a new version, with pictures; =2 also starts the update.
        if let step = ProcessInfo.processInfo.environment["NFS_LAUNCHER_SNAPSHOT_UPDATE"] {
            Task { @MainActor in
                func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
                await pause(1)
                shot("update_1.png")
                for _ in 0..<60 where model.isCheckingForUpdate { await pause(1) }
                if model.updateSummary == nil { model.checkForUpdate(asked: true) }
                for _ in 0..<60 where model.isCheckingForUpdate { await pause(1) }
                await pause(1.5)
                shot("update_2.png")
                model.showWhatsNew = false
                await pause(1)
                shot("update_3.png")
                print(model.updateSummary.map { "New version: " + $0 } ?? model.statusNote)
                if step == "2", model.updateSummary != nil { model.startUpdate() } else { exit(0) }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            NSApp.windows.first(where: { $0.isVisible })?.setContentSize(NSSize(width: 600, height: 820))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                shot("launcher_1.png")
                model.showAdvancedGraphics = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    shot("launcher_2.png")
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private var launcherBody: some View {
        VStack(spacing: 0) {
            headerBar
            if let summary = model.updateSummary {
                updateBanner(summary)
            }
            Divider()
            settingsForm
            Divider()
            footerBar
        }
    }

    private func updateBanner(_ summary: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(accentOrange)
            VStack(alignment: .leading, spacing: 1) {
                Text("Update available")
                    .font(.callout.weight(.semibold))
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer()
            Button("What\u{2019}s new") { model.showWhatsNew = true }
                .buttonStyle(.link)
            Button("Update\u{2026}") { model.confirmUpdate = true }
                .disabled(model.isRunning || model.isPreparing)
                .confirmationDialog("Update to the newest version?", isPresented: $model.confirmUpdate) {
                    Button("Back up save and update") { model.startUpdate() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Your saved game is backed up to Documents/NFS Most Wanted Saves and kept. The old build is deleted and the game is built again from your own game file: 20-40 minutes in a Terminal window. The launcher closes and reopens when it is done.")
                }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(accentOrange.opacity(0.08))
    }

    private var zenLogo: NSImage? {
        guard let url = Bundle.main.url(forResource: "ZenLogo", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        return image
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 40, height: 40)
                if let logo = zenLogo {
                    // Zen Recomp's ens\u{014D} (a template image: tinted like the rest of the launcher).
                    Image(nsImage: logo)
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 30, height: 30)
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "car.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("MOST WANTED")
                    .font(.system(size: 22, weight: .heavy).italic())
                    .tracking(0.5)
                    .foregroundStyle(.white)
                Text("Wii U Native Port  \u{2022}  Launcher & Settings")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            }

            Spacer()

            if model.isRunning || model.isPreparing {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                    Text(model.statusNote)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                }
            } else if !model.statusNote.isEmpty {
                Text(model.statusNote)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .overlay(alignment: .bottomTrailing) { coffeeLink }
        .background(LinearGradient(colors: [accentOrange, coverRedDark], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    /// A small, quiet link in the header's bottom right corner (never a pop-up or a badge).
    private var coffeeLink: some View {
        Link(destination: URL(string: "https://buymeacoffee.com/zenrecomp")!) {
            HStack(spacing: 4) {
                Image(systemName: "cup.and.saucer.fill")
                Text("Buy me a coffee")
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help("Opens buymeacoffee.com/zenrecomp in your browser")
        .padding(.trailing, 12)
        .padding(.bottom, 6)
    }

    /// A binding to one Advanced graphics option: changing it re-checks which preset (or Custom) the options match.
    private func custom<T>(_ kp: WritableKeyPath<LauncherSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: kp] },
            set: { v in
                model.settings[keyPath: kp] = v
                model.settings.graphicsPreset = GraphicsPreset.matching(model.settings)
            }
        )
    }

    private var settingsForm: some View {
        Form {
            Section {
                SettingRow(
                    title: "Graphics preset",
                    subtitle: model.settings.graphicsPreset.subtitle
                ) {
                    Picker("", selection: Binding(
                        get: { model.settings.graphicsPreset },
                        set: { p in
                            if p == .custom { model.showAdvancedGraphics = true; model.settings.graphicsPreset = .custom }
                            else { p.apply(to: &model.settings) }
                        }
                    )) {
                        ForEach(GraphicsPreset.allCases) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                Text("Detected \(MacChip.current.summary), \(PictureShape.forScreen.shortName) screen. Recommended: \(MacChip.current.recommendedPreset.label)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                DisclosureGroup(isExpanded: $model.showAdvancedGraphics) {
                    SettingRow(
                        title: "Frame rate",
                        subtitle: model.settings.frameRate == .true60
                            ? "Native 60: every frame is a real game frame (no flicker). The others are experimental"
                            : "Experimental: 30 is the game's own; Smooth 60 and 120 add generated frames (can flicker)"
                    ) {
                        Picker("", selection: custom(\.frameRate)) {
                            ForEach(FrameRateMode.allCases) { fps in
                                Text(fps.available ? fps.label : fps.label + " - needs a 120 Hz screen").tag(fps)
                                    .disabled(!fps.available)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    SettingRow(
                        title: "MetalFX upscaling",
                        subtitle: "Off: the game's picture is stretched to the screen without MetalFX (softer, slightly cooler)"
                    ) {
                        Toggle("", isOn: custom(\.metalFXUpscale))
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    SettingRow(
                        title: "Render resolution",
                        subtitle: "What the game draws (input); MetalFX upscales it to the output resolution"
                    ) {
                        Picker("", selection: custom(\.resolution)) {
                            ForEach(MetalFXResolution.allCases) { v in
                                Text(v.label).tag(v)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    SettingRow(
                        title: "Output resolution",
                        subtitle: "What MetalFX upscales to (\(model.settings.pictureShape.aspectValue)). Lower = cooler, a bit softer; never larger than the screen"
                    ) {
                        Picker("", selection: custom(\.outputResolution)) {
                            ForEach(OutputResolution.options(aspect: model.settings.pictureShape.aspectValue), id: \.value) { v in
                                Text(v.label).tag(v.value)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                        .disabled(!model.settings.metalFXUpscale)
                    }

                    SettingRow(
                        title: "Texture filtering",
                        subtitle: "Sharper roads and textures at an angle; higher = a little warmer"
                    ) {
                        Picker("", selection: custom(\.filtering)) {
                            ForEach(TextureFiltering.allCases) { v in
                                Text(v.label).tag(v)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    SettingRow(
                        title: "Reflection updates",
                        subtitle: "How often car and world reflections are redrawn; less often = cooler"
                    ) {
                        Picker("", selection: custom(\.reflections)) {
                            ForEach(ReflectionUpdates.allCases) { v in
                                Text(v.label).tag(v)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    SettingRow(
                        title: "Sharpening",
                        subtitle: "Applied after upscaling"
                    ) {
                        Picker("", selection: custom(\.sharpening)) {
                            ForEach(SharpeningMode.allCases) { v in
                                Text(v.label).tag(v)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    SettingRow(
                        title: "Anti-aliasing",
                        subtitle: "Extra FXAA smooths jagged edges"
                    ) {
                        Picker("", selection: $model.settings.antiAliasing) {
                            ForEach(AntiAliasingMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                } label: {
                    Text("Advanced graphics")
                }
            } header: {
                Text("Graphics")

            }

            Section {
                SettingRow(
                    title: "Picture shape",
                    subtitle: "How the game fits your screen. Ultrawide shows more at the sides (experimental: for ultrawide monitors; bars on a MacBook)"
                ) {
                    Picker("", selection: Binding(
                        get: { model.settings.pictureShape },
                        set: { shape in
                            model.settings.pictureShape = shape
                            model.settings.outputResolution = OutputResolution.nearest(
                                to: model.settings.outputResolution, aspect: shape.aspectValue)
                            if model.settings.graphicsPreset != .custom { model.settings.graphicsPreset.apply(to: &model.settings) }
                        }
                    )) {
                        ForEach(PictureShape.allCases) { shape in
                            Text(shape.label).tag(shape)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

            } header: {
                Text("Display")
            }

            Section {
                SettingRow(
                    title: "Metal performance HUD",
                    subtitle: "Live fps, frame time, GPU, and resolution overlay"
                ) {
                    Toggle("", isOn: $model.settings.metalHUD)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                DisclosureGroup(isExpanded: $model.showAdvanced) {
                    SettingRow(
                        title: "VSync",
                        subtitle: "On: even frame pacing, never tears (recommended). Off: slightly lower delay, uneven frames"
                    ) {
                        Picker("", selection: $model.settings.vsync) {
                            ForEach(VSyncMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    SettingRow(
                        title: "Game CPU threads",
                        subtitle: "Multi-core prevents slow-motion; one core runs cooler and avoids a rare crash"
                    ) {
                        Picker("", selection: $model.settings.cpuThreads) {
                            ForEach(CPUThreadsMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                } label: {
                    Text("Advanced")
                }
            } header: {
                Text("Performance")
            }

            Section {
                SettingRow(
                    title: model.controllers.isEmpty ? "No controller connected" : model.controllers.joined(separator: ", "),
                    subtitle: "Supported: Xbox One / Series, PlayStation DualShock 4 and DualSense, Nintendo Switch Pro, and other MFi / 8BitDo pads, by USB or Bluetooth. Keyboard always works."
                ) {
                    Image(systemName: model.controllers.isEmpty ? "gamecontroller" : "checkmark.circle.fill")
                        .foregroundStyle(model.controllers.isEmpty ? Color.secondary : Color.green)
                        .font(.title3)
                }

                SettingRow(
                    title: "Controller face buttons",
                    subtitle: "Bottom button confirms in Xbox / PlayStation layout (resets the button map below)"
                ) {
                    Picker("", selection: Binding(get: { model.settings.faceButtons }, set: { model.setFaceButtons($0) })) {
                        ForEach(FaceButtonsMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                SettingRow(
                    title: "Analog throttle & brake (RT / LT)",
                    subtitle: "Gentle partial control; off acts like Wii U on/off triggers"
                ) {
                    Toggle("", isOn: $model.settings.analogTriggers)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                DisclosureGroup("Controller buttons", isExpanded: $model.showPadMap) {
                    Text("RT accelerates (ZR), LT brakes / reverses (ZL), the left stick steers. Those stay fixed; every button below can send any GamePad input.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(PadLayout.buttons) { button in
                        LabeledContent(button.label) {
                            Picker("", selection: Binding(
                                get: { model.settings.padMap[button.sdl] ?? "NONE" },
                                set: { model.settings.padMap[button.sdl] = $0 }
                            )) {
                                ForEach(PadLayout.wiiuInputs, id: \.0) { input in
                                    Text(input.1).tag(input.0)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 220)
                        }
                    }
                }

                DisclosureGroup("Keyboard keys", isExpanded: $model.showKeyMap) {
                    Text("Click a key, then press the new one (Esc cancels). A key already in use swaps places.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(KeyboardMap.inputs) { input in
                        LabeledContent(input.label) {
                            Button(model.capturingKey == input.id ? "Press a key…" : KeyboardMap.name(model.keys[input.id] ?? input.defaultKey)) {
                                if model.capturingKey == input.id { model.stopKeyCapture() } else { model.startKeyCapture(input.id) }
                            }
                            .frame(minWidth: 120)
                        }
                    }
                    Button("Reset keys") { model.resetKeys() }
                }

                // Outside the groups: there is no menu in the game to find it in.
                Text("Quit the game: hold View / Share and Menu / Options for 2 seconds, or press Cmd+Q.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Controls")
            }

            Section {
                SettingRow(
                    title: "Sound output",
                    subtitle: "Dolby Digital (experimental) needs a TV or soundbar over HDMI and may stutter; Stereo works everywhere"
                ) {
                    Picker("", selection: $model.settings.soundOutput) {
                        ForEach(SoundOutputMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            } header: {
                Text("Sound")
            }
        }
        .formStyle(.grouped)
        .disabled(model.isRunning || model.isPreparing)
    }

    private var footerBar: some View {
        VStack(spacing: 10) {
            footerButtons
            if !model.isManaged {
                Button(model.updateSummary != nil ? "Update now" : model.isCheckingForUpdate ? "Checking\u{2026}" : "Check for updates") {
                    if model.updateSummary != nil { model.showWhatsNew = true } else { model.checkForUpdate(asked: true) }
                }
                .buttonStyle(.link)
                .disabled(model.isRunning || model.isPreparing || model.isCheckingForUpdate)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var footerButtons: some View {
        HStack {
            Button {
                model.restoreRecommended()
            } label: {
                Label("Restore recommended", systemImage: "arrow.counterclockwise")
            }
            .disabled(model.isRunning || model.isPreparing)

            Menu {
                Button("Back up now") { model.backUpSave() }
                Button("Restore a backup\u{2026}") { model.restoreSave() }
                Button("Show backups in Finder") { model.showBackups() }
                Divider()
                Button("New game\u{2026}") { model.confirmNewGame = true }
            } label: {
                Label("Saves", systemImage: "externaldrive")
            }
            .fixedSize()
            .disabled(model.isRunning || model.isPreparing)
            .confirmationDialog("Start a new game?", isPresented: $model.confirmNewGame) {
                Button("Back up, clear and play", role: .destructive) { model.startNewGame() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your career progress and in-game settings are backed up to Documents/NFS Most Wanted Saves, then cleared, and the game starts from the beginning.")
            }

            Spacer()

            Button {
                model.play()
            } label: {
                Label(model.isRunning ? "Running..." : "Play", systemImage: "play.fill")
                    .frame(minWidth: 110)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isRunning || model.isPreparing)
        }
    }

    private var missingRepoView: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 42))
                .foregroundStyle(accentOrange)

            Text("Game folder not found")
                .font(.title2.weight(.semibold))

            Text("Could not find game_wiiu/ in the repository. Run mac/setup_wiiu.sh or set NFS_REPO_ROOT to your checkout path.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            VStack(alignment: .leading, spacing: 6) {
                Text("Checked locations:")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(model.checkedCandidates.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.source)
                            .font(.caption.weight(.medium))
                        Text(item.url.path)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: 440, alignment: .leading)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

            Button("Try Again") {
                model.reloadRepo()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct LaunchErrorSheet: View {
    let failure: LaunchFailure
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(accentOrange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(failure.title)
                        .font(.headline)
                    Text(failure.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            ScrollView {
                Text(failure.logTail)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(10)
            }
            .frame(minHeight: 160, maxHeight: 260)
            .background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))

            if let report = failure.report {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Help us fix it: send this crash report")
                        .font(.subheadline.weight(.semibold))
                    Text("Only your Mac model, macOS version, game settings and the end of the game log. Your name, folders and network details are removed. It opens as a GitHub issue that you review and submit yourself.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("See exactly what will be sent") { NSWorkspace.shared.open(report.fileURL) }
                            .buttonStyle(.link)
                        Spacer()
                        Button("Send report") { report.send() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding(10)
                .background(accentOrange.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            }

            HStack {
                if let url = failure.logURL {
                    Button("Reveal play.log") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(failure.logTail, forType: .string)
                }
                Spacer()
                Button("OK") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500)
    }
}

// MARK: - App Entry Point

@MainActor
final class LauncherAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct NFSLauncherApp: App {
    @NSApplicationDelegateAdaptor(LauncherAppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("NFS Most Wanted", id: "main") {
            ContentView()
        }
        .defaultSize(width: 560, height: 700)
        .windowResizability(.contentMinSize)
    }
}
