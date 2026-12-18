import Foundation

/// An RGB color as 8-bit channels.
public struct LightColor: Codable, Hashable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let black = LightColor(red: 0, green: 0, blue: 0)
}

/// One LED animation slot of the image ("SLED mode" in Bloody7). The J90S has 15 LEDs ("Standard15").
public enum LightingEffect: Codable, Hashable, Sendable {
    /// Built-in color cycle (Bloody7 "ckAlgorithm" type 0).
    case rainbow
    /// All LEDs in one color.
    case solid(LightColor)
    /// All LEDs breathing in one color; speed 1 (fastest) … 5 (slowest), see `breathingCycle(speed:)`.
    case breathing(LightColor, speed: Int)
    /// LEDs off.
    case off

    static let ledCount = 15
    /// Frame size in words for 15-LED mice (Bloody7 0x5e55a8: 29 words for this LED count).
    static let frameWords = 29
    /// Programs longer than this are stored once and shared by all LED slots (see `ImageBuilder`).
    static let sharedProgramThreshold = 64

    /// Length of one breath in seconds for speed 1 (fastest) … 5 (slowest).
    public static func breathingCycle(speed: Int) -> Double {
        [2.0, 3.0, 4.0, 5.5, 7.5][min(max(speed, 1), 5) - 1]
    }

    /// LED duty 0…1 at `phase` 0…1 of a breath: a raised cosine, squared so the fade looks even to the eye.
    public static func breathingLevel(phase: Double) -> Double {
        let level = (1 - cos(2 * Double.pi * phase)) / 2
        return level * level
    }

    /// Words of one SLED slot program, mirroring Bloody7's Oc_sled encoders:
    /// - algorithm: `[0, effectIndex]`
    /// - full color / animation: `[1, breathingPeriod, frame…, 4 (replay), 0 (reserved)]`, each frame being
    ///   `[3, duration in ms, R,G,B bytes of every LED packed little-endian]` (Bloody7 multiplies the frame delay in
    ///   seconds by 1000). A static color is one 1024 ms frame that replays forever.
    ///
    /// Breathing is drawn as an animation of brightness frames with the period word left at 0. The firmware's own
    /// breathing (a non-zero period, Bloody7 always writes 2) only gives a constant light or a jumpy flash on the J90S
    /// for most values, so it cannot provide adjustable, smooth speeds.
    func words() -> [UInt16] {
        switch self {
        case .rainbow:
            return [0x0000, 0x0000]
        case .solid(let color):
            return animation([(Self.colorWords(color), 0x400)])
        case .breathing(let color, let speed):
            return animation(Self.breathingFrames(color: color, speed: speed))
        case .off:
            return animation([(Self.colorWords(.black), 0x400)])
        }
    }

    private func animation(_ frames: [(colors: [UInt16], milliseconds: Int)]) -> [UInt16] {
        [0x0001, 0x0000] + frames.flatMap { [0x0003, UInt16(min($0.milliseconds, 0xFFFF))] + $0.colors } + [0x0004, 0x0000]
    }

    /// One breath at about 70 ms per frame, 32…60 frames (Bloody7's largest animation for 15-LED mice has 60 frames
    /// of 50 ms); runs of identical frames are merged into longer ones.
    static func breathingFrames(color: LightColor, speed: Int) -> [(colors: [UInt16], milliseconds: Int)] {
        let cycle = breathingCycle(speed: speed) * 1000
        let count = min(max(Int((cycle / 140).rounded()) * 2, 32), 60)
        var frames: [(colors: [UInt16], milliseconds: Int)] = []
        var elapsed = 0
        for index in 0..<count {
            // Whole-millisecond frame ends keep the cycle length exact despite rounding.
            let end = Int((cycle * Double(index + 1) / Double(count)).rounded())
            let level = breathingLevel(phase: Double(index) / Double(count))
            let colors = colorWords(color.scaled(by: level))
            if let last = frames.last, last.colors == colors {
                frames[frames.count - 1].milliseconds += end - elapsed
            } else {
                frames.append((colors, end - elapsed))
            }
            elapsed = end
        }
        return frames
    }

    /// The color bytes of all LEDs, padded to the frame size and packed into words.
    static func colorWords(_ color: LightColor) -> [UInt16] {
        var bytes = [UInt8](repeating: 0, count: (frameWords - 2) * 2)
        for led in 0..<ledCount {
            bytes[led * 3] = color.red
            bytes[led * 3 + 1] = color.green
            bytes[led * 3 + 2] = color.blue
        }
        return stride(from: 0, to: bytes.count, by: 2).map { UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8 }
    }

    /// Color used for the per-profile backlight words of the image.
    var representativeColor: LightColor {
        switch self {
        case .rainbow, .off: .black
        case .solid(let color), .breathing(let color, _): color
        }
    }
}

extension LightColor {
    func scaled(by factor: Double) -> LightColor {
        func channel(_ value: UInt8) -> UInt8 { UInt8((Double(value) * min(max(factor, 0), 1)).rounded()) }
        return LightColor(red: channel(red), green: channel(green), blue: channel(blue))
    }
}
