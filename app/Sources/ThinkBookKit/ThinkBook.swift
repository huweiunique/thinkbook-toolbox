import Foundation

/// The Vantage features, implemented on top of the VPC2004 ACPI methods.
/// Bit layouts: see docs/vantage-reverse-engineering.md.
public enum PerformanceMode: String, CaseIterable, Identifiable, Sendable {
    case batterySaving, intelligentCooling, extremePerformance
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .batterySaving: return L("Battery Saving")
        case .intelligentCooling: return L("Intelligent Cooling")
        case .extremePerformance: return L("Extreme Performance")
        }
    }

    public var symbol: String {
        switch self {
        case .batterySaving: return "leaf"
        case .intelligentCooling: return "wind"
        case .extremePerformance: return "bolt"
        }
    }
}

public enum KeyboardBacklight: UInt32, CaseIterable, Identifiable, Sendable {
    case off = 0, low = 1, high = 2, auto = 3
    public var id: UInt32 { rawValue }
    public var title: String {
        switch self {
        case .off: return L("Off")
        case .low: return L("Low")
        case .high: return L("High")
        case .auto: return L("Auto")
        }
    }
}

public struct ToolboxState: Sendable, Equatable {
    public var conservationMode: Bool?
    public var rapidCharge: Bool?
    public var fnLock: Bool?
    public var alwaysOnUSB: Bool?
    public var keyboardBacklight: KeyboardBacklight?
    public var keyboardBacklightLevels: [KeyboardBacklight] = []
    public var performanceMode: PerformanceMode?
    public var dytcVersion: Int?
    public var rawGBMD: UInt32?
    public var rawHALS: UInt32?
    public var rawDYTC: UInt32?

    public init() {}
}

public final class ThinkBook {
    public let vpc: VPCConnection

    // GBMD bits
    static let bmRapidCharge: UInt32 = 1 << 2
    static let bmConservation: UInt32 = 1 << 5
    // HALS bits
    static let halsKbdSupport: UInt32 = 1 << 4
    static let halsKbdOn: UInt32 = 1 << 5
    static let halsUsbSupport: UInt32 = 1 << 6
    static let halsUsbOn: UInt32 = 1 << 7
    static let halsFnLockSupport: UInt32 = 1 << 9
    static let halsFnLockOn: UInt32 = 1 << 10
    // DYTC
    static let dytcQuery: UInt32 = 0
    static let dytcGet: UInt32 = 2
    static let dytcFuncMMC: UInt32 = 0xB
    static let dytcModePerform: UInt32 = 0x2
    static let dytcModeLowPower: UInt32 = 0x3
    static let dytcModeBalance: UInt32 = 0xF
    // KBLC
    // KBLC(1) returns (type << 1) | 1 — bit 0 is a success flag, not part of the type
    // (DSDT: Return (KBGC | One)). Types match Linux ideapad-laptop.
    static let kblTristate: UInt32 = 0x2
    static let kblTristateAuto: UInt32 = 0x3

    private var kblType: UInt32?

    public init() throws {
        vpc = try VPCConnection()
    }

    public var writesEnabled: Bool { vpc.writesEnabled }

    private func requireWrites() throws {
        guard writesEnabled else { throw VPCError.unsupported(L("Firmware writes in diagnostic mode")) }
    }

    private static func mode(from status: UInt32) -> PerformanceMode? {
        let function = (status >> 8) & 0xF
        let mode = (status >> 12) & 0xF
        switch (function, mode) {
        case (0xB, 2), (7, _): return .extremePerformance
        case (0xB, 3), (8, _): return .batterySaving
        case (0, 0xF): return .intelligentCooling
        default: return nil
        }
    }

    static func dytcSet(_ function: UInt32, _ mode: UInt32, _ on: Bool) -> UInt32 {
        1 | (function << 12) | (mode << 16) | ((on ? 1 : 0) << 20)
    }

    // MARK: - Read everything

    public func readState() -> ToolboxState {
        var s = ToolboxState()

        if let gbmd = try? vpc.call(.GBMD) {
            s.rawGBMD = gbmd
            s.conservationMode = gbmd & Self.bmConservation != 0
            s.rapidCharge = gbmd & Self.bmRapidCharge != 0
        }

        if let hals = try? vpc.call(.HALS) {
            s.rawHALS = hals
            if hals & Self.halsFnLockSupport != 0 { s.fnLock = hals & Self.halsFnLockOn != 0 }
            if hals & Self.halsUsbSupport != 0 { s.alwaysOnUSB = hals & Self.halsUsbOn != 0 }
            if kblType == nil, hals & Self.halsKbdSupport != 0 {
                s.keyboardBacklightLevels = [.off, .high]
                s.keyboardBacklight = hals & Self.halsKbdOn != 0 ? .high : .off
            }
        }

        if let type = kblType {
            s.keyboardBacklightLevels = type == Self.kblTristateAuto ? [.off, .low, .high, .auto] : [.off, .low, .high]
            if let r = try? vpc.call(.KBLC, (type << 4) | 0x2) {
                s.keyboardBacklight = KeyboardBacklight(rawValue: min((r >> 1) & 0x7FFF, 3))
            }
        }

        if let q = try? vpc.call(.DYTC, Self.dytcQuery), (q >> 8) & 1 == 1 {
            s.dytcVersion = Int((q >> 28) & 0xF)
            if let g = try? vpc.call(.DYTC, Self.dytcGet) {
                s.rawDYTC = g
                s.performanceMode = Self.mode(from: g)
            }
        }
        return s
    }

    // MARK: - Battery

    public func setConservationMode(_ on: Bool) throws {
        try setBatteryMode(on ? 0x03 : 0x05, bit: Self.bmConservation,
                           opposite: Self.bmRapidCharge, on: on)
    }

    public func setRapidCharge(_ on: Bool) throws {
        try setBatteryMode(on ? 0x07 : 0x08, bit: Self.bmRapidCharge,
                           opposite: Self.bmConservation, on: on)
    }

    private func setBatteryMode(_ command: UInt32, bit: UInt32, opposite: UInt32, on: Bool) throws {
        try requireWrites()
        let before = try vpc.call(.GBMD)
        if (before & bit != 0) == on && (!on || before & opposite == 0) { return }
        try vpc.call(.SBMC, command) // 21D1 firmware clears the opposite mode on enable.
        let after = try vpc.call(.GBMD)
        guard (after & bit != 0) == on, !on || after & opposite == 0 else {
            throw VPCError.unsupported(L("Battery mode change was not confirmed by firmware"))
        }
    }

    // MARK: - Keyboard / USB

    public func setFnLock(_ on: Bool) throws { try vpc.call(.SALS, on ? 0x0E : 0x0F) }

    public func setAlwaysOnUSB(_ on: Bool) throws { try vpc.call(.SALS, on ? 0x0A : 0x0B) }

    public func setKeyboardBacklight(_ level: KeyboardBacklight) throws {
        if let type = kblType {
            if level == .auto && type != Self.kblTristateAuto { throw VPCError.unsupported(L("Auto keyboard backlight")) }
            try vpc.call(.KBLC, (level.rawValue << 16) | (type << 4) | 0x3)
        } else {
            try vpc.call(.SALS, level == .off ? 0x09 : 0x08)
        }
    }

    // MARK: - Performance (Intelligent Cooling)

    public func setPerformanceMode(_ mode: PerformanceMode) throws {
        try requireWrites()
        let q = try vpc.call(.DYTC, Self.dytcQuery)
        guard (q >> 8) & 1 == 1 else { throw VPCError.unsupported(L("DYTC performance control")) }
        let current = try vpc.call(.DYTC, Self.dytcGet)
        if Self.mode(from: current) == mode { return }
        // Do not clear active firmware overrides; report them rather than resetting all of DYTC.
        let function = (current >> 8) & 0xF
        let overrideFlags: UInt32 = 0x17FC0000 // modes other than standard and MMC
        guard (function == 0 || function == Self.dytcFuncMMC),
              current & overrideFlags == 0 else {
            throw VPCError.unsupported(L("Another Lenovo thermal policy is active"))
        }
        let requested: UInt32
        switch mode {
        case .batterySaving: requested = Self.dytcModeLowPower
        case .intelligentCooling: requested = Self.dytcModeBalance
        case .extremePerformance: requested = Self.dytcModePerform
        }
        try vpc.call(.DYTC, Self.dytcSet(Self.dytcFuncMMC, requested, true))
        let actual = try vpc.call(.DYTC, Self.dytcGet)
        guard Self.mode(from: actual) == mode else {
            throw VPCError.unsupported(L("Performance mode change was not confirmed by firmware"))
        }
    }
}
