import Foundation
import CryptoKit

// In-app updates from the GitHub releases of pandariayu/thinkbook-toolbox (public, so no token).
//
//   check():   GET /repos/…/releases/latest, compare its tag with this app's version.
//   install(): download ThinkBookToolbox-<v>.dmg and its .sha256, check the hash, mount the DMG,
//              check the app inside (bundle id, version, valid signature with our designated
//              requirement), copy it next to the running app, then quit and let a tiny shell
//              script swap the two and relaunch.
//
// The app is ad-hoc signed, so these checks protect against a broken or wrong download, not
// against someone who controls the GitHub repo: trust is GitHub + HTTPS, as with a manual download.

public struct AppRelease: Equatable, Sendable {
    public let version: String
    public let notes: String
    let dmgURL: URL
    let sha256URL: URL
}

public enum UpdateError: Error, CustomStringConvertible {
    case badResponse(String)
    case noAsset
    case hashMismatch
    case badApp(String)
    case cannotWrite(String)

    public var description: String {
        switch self {
        case .badResponse(let why): return L("Could not check for updates: %@", why)
        case .noAsset: return L("The latest release has no DMG to install.")
        case .hashMismatch: return L("The download is damaged (SHA-256 mismatch). Nothing was installed.")
        case .badApp(let why): return L("The downloaded app failed a check (%@). Nothing was installed.", why)
        case .cannotWrite(let path): return L("Can't replace the app in %@. Move ThinkBook Toolbox to Applications, or update it from the DMG by hand.", path)
        }
    }
}

public enum Updater {
    public static let repo = "pandariayu/thinkbook-toolbox"
    static let bundleID = "local.thinkbook.Toolbox"

    public static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// "1.10.0" > "1.9.2"; a leading "v" is ignored. Pre-releases ("1.10.0-beta.2") sort before
    /// the release they lead to ("1.10.0"), so a beta build still updates to the official version.
    /// (Betas are published as GitHub pre-releases, which /releases/latest never returns, so the
    /// updater itself only ever offers official versions.)
    public static func isNewer(_ a: String, than b: String) -> Bool {
        func split(_ s: String) -> (core: [Int], pre: String?) {
            let t = s.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let halves = t.split(separator: "-", maxSplits: 1).map(String.init)
            let core = (halves.first ?? "").split(separator: ".").map { Int($0) ?? 0 }
            return (core, halves.count > 1 ? halves[1] : nil)
        }
        let (x, xp) = split(a), (y, yp) = split(b)
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        switch (xp, yp) {
        case (nil, nil): return false
        case (nil, _?): return true            // 1.10.0 > 1.10.0-beta.1
        case (_?, nil): return false           // 1.10.0-beta.1 < 1.10.0
        case let (p?, q?):                     // beta.2 > beta.1, beta.10 > beta.9
            return p.compare(q, options: .numeric) == .orderedDescending
        }
    }

    public static func check() async throws -> AppRelease? {
        throw UpdateError.badResponse("Upstream updates are disabled in the 21D1 candidate.")
    }

    public static func install(_ r: AppRelease, step: @escaping @Sendable (String) -> Void) async throws {
        throw UpdateError.badApp("Upstream updates are disabled in the 21D1 candidate.")
    }
}
