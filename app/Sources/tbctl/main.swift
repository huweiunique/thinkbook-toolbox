import Foundation
import ThinkBookKit

let usage = """
tbctl 21D1 — ThinkBook 16+ power management
  tbctl status
  tbctl conservation on|off
  tbctl rapid on|off
  tbctl perf saving|cooling|extreme
"""
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
func state(_ value: Bool?) -> String {
    value.map { $0 ? "on" : "off" } ?? "unavailable"
}
let args = Array(CommandLine.arguments.dropFirst())
if args == ["--help"] || args == ["-h"] { print(usage); exit(0) }
guard let command = args.first, ["status", "conservation", "rapid", "perf"].contains(command),
      args.count == (command == "status" ? 1 : 2) else { fail(usage) }
if ["conservation", "rapid"].contains(command), !["on", "off"].contains(args[1]) { fail(usage) }

do {
    let tb = try ThinkBook()
    switch command {
    case "status": break
    case "conservation": try tb.setConservationMode(args[1] == "on")
    case "rapid": try tb.setRapidCharge(args[1] == "on")
    case "perf":
        let modes: [String: PerformanceMode] = [
            "saving": .batterySaving, "cooling": .intelligentCooling, "extreme": .extremePerformance
        ]
        guard let mode = modes[args[1]] else { fail(usage) }
        try tb.setPerformanceMode(mode)
    default: fail(usage)
    }
    let data = tb.readState()
    let sensors = tb.readSensors()
    print("21D1 controls: \(tb.writesEnabled ? "enabled" : "diagnostic only")")
    print("Conservation: \(state(data.conservationMode)) · Rapid charge: \(state(data.rapidCharge))")
    print("Mode: \(data.performanceMode?.title ?? "unavailable or overridden")")
    print("CPU thermal zone: \(sensors?.cpuTempC.map { "\($0) °C" } ?? "unavailable")")
    print("GPU temperature: not validated · Fan RPM: not validated")
} catch { fail("error: \(error)") }
