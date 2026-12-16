import Foundation
import UIKit

/// Checks GitHub Releases for a newer build and installs it from inside TagLens.
///
/// Inside LiveContainer, TagLens's app folder is writable, so the update is downloaded, unpacked and
/// swapped in place. LiveContainer's own settings for the app (its data folder, signing) are carried
/// over, and the app is marked for re-patching so LiveContainer signs the new version on next launch.
@MainActor
final class UpdateChecker: ObservableObject {
    static let owner = "Seifonyx"
    static let repo = "TagLens"

    static var releasesPage: URL { URL(string: "https://github.com/\(owner)/\(repo)/releases/latest")! }
    static var sourceURL: String { "https://github.com/\(owner)/\(repo)/releases/latest/download/apps.json" }

    enum InstallState: Equatable {
        case idle
        case downloading(Double)
        case installing
        case ready
        case failed(String)
    }

    @Published private(set) var latestBuild: Int?
    @Published private(set) var latestName: String?
    @Published private(set) var latestNotes: String?
    @Published private(set) var latestSize: Int?
    @Published private(set) var checking = false
    @Published private(set) var lastChecked: Date?
    @Published var error: String?
    /// Drives the update sheet.
    @Published var showSheet = false
    @Published private(set) var install: InstallState = .idle

    private var latestIPA: URL?
    @Published private(set) var latestPage: URL?

    let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    let currentBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0

    var updateAvailable: Bool { (latestBuild ?? 0) > currentBuild && latestIPA != nil }

    /// True when running inside LiveContainer, which keeps its notes about the app next to it.
    var installsInPlace: Bool {
        let bundle = Bundle.main.bundleURL
        if FileManager.default.fileExists(atPath: bundle.appendingPathComponent("LCAppInfo.plist").path) { return true }
        let info = NSDictionary(contentsOf: bundle.appendingPathComponent("Info.plist"))
        return info?["LCPatchRevision"] != nil
    }

    private struct Release: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let assets: [Asset]
        struct Asset: Decodable {
            let name: String
            let size: Int?
            let browser_download_url: String
        }
    }

    init() {
        Self.removeLeftovers()
    }

    /// `silent`: the automatic launch check. Offers the update at most once per build.
    func check(silent: Bool) async {
        guard !checking else { return }
        checking = true
        error = nil
        defer { checking = false }

        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.owner)/\(Self.repo)/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                if !silent { error = "GitHub didn’t answer (status \((response as? HTTPURLResponse)?.statusCode ?? 0))." }
                return
            }
            let release = try JSONDecoder().decode(Release.self, from: data)
            latestBuild = Int(release.tag_name.replacingOccurrences(of: "build-", with: ""))
            latestName = release.name ?? release.tag_name
            latestNotes = Self.cleanNotes(release.body)
            latestPage = URL(string: release.html_url)
            let ipa = release.assets.first { $0.name.hasSuffix(".ipa") }
            latestIPA = ipa.flatMap { URL(string: $0.browser_download_url) }
            latestSize = ipa?.size
            lastChecked = Date()

            let skipped = UserDefaults.standard.integer(forKey: "skippedBuild")
            if silent, updateAvailable, let latestBuild, latestBuild != skipped, install == .idle {
                showSheet = true
            }
        } catch {
            if !silent { self.error = error.localizedDescription }
        }
    }

    func skipThisBuild() {
        if let latestBuild { UserDefaults.standard.set(latestBuild, forKey: "skippedBuild") }
    }

    // MARK: Install

    var busy: Bool {
        switch install {
        case .downloading, .installing: return true
        default: return false
        }
    }

    func installUpdate() {
        guard let ipa = latestIPA, !busy, install != .ready else { return }
        if installsInPlace {
            Task { await installInPlace(from: ipa) }
        } else {
            handOffThroughSafari(ipa)
        }
    }

    /// Ends this run so LiveContainer can sign and start the new version.
    func restart() {
        exit(0)
    }

    private func installInPlace(from ipa: URL) async {
        install = .downloading(0)
        do {
            let data = try await download(ipa)
            install = .installing
            try await Task.detached(priority: .userInitiated) {
                try UpdateChecker.replaceBundle(with: data)
            }.value
            UserDefaults.standard.removeObject(forKey: "skippedBuild")
            install = .ready
        } catch {
            install = .failed(error.localizedDescription)
        }
    }

    private func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        let (stream, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateFailure("The download failed (status \((response as? HTTPURLResponse)?.statusCode ?? 0)).")
        }
        let expected = max(Int(http.expectedContentLength), latestSize ?? 0)
        var data = Data()
        if expected > 0 { data.reserveCapacity(expected) }
        var chunk = [UInt8]()
        chunk.reserveCapacity(65_536)
        for try await byte in stream {
            chunk.append(byte)
            if chunk.count == 65_536 {
                data.append(contentsOf: chunk)
                chunk.removeAll(keepingCapacity: true)
                if expected > 0 { install = .downloading(min(1, Double(data.count) / Double(expected))) }
            }
        }
        data.append(contentsOf: chunk)
        install = .downloading(1)
        return data
    }

    /// Unpacks the IPA next to the running app, carries LiveContainer's notes over, and swaps the folders.
    nonisolated static func replaceBundle(with ipa: Data) throws {
        let fm = FileManager.default
        let current = Bundle.main.bundleURL
        let work = fm.temporaryDirectory.appendingPathComponent("TagLensUpdate-\(UUID().uuidString)")
        try ZipReader.extract(ipa, to: work)

        let payload = work.appendingPathComponent("Payload")
        guard let fresh = try fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil)
            .first(where: { $0.pathExtension == "app" }) else {
            throw UpdateFailure("The download has no app inside.")
        }

        let oldInfoURL = current.appendingPathComponent("Info.plist")
        let newInfoURL = fresh.appendingPathComponent("Info.plist")
        guard let oldInfo = NSDictionary(contentsOf: oldInfoURL) as? [String: Any],
              var newInfo = NSDictionary(contentsOf: newInfoURL) as? [String: Any],
              let executable = newInfo["CFBundleExecutable"] as? String,
              fm.fileExists(atPath: fresh.appendingPathComponent(executable).path) else {
            throw UpdateFailure("The downloaded app is incomplete.")
        }
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)],
                             ofItemAtPath: fresh.appendingPathComponent(executable).path)

        // LiveContainer's per-app settings: data folder, signing, options. Keep them all, but ask for a
        // fresh patch so LiveContainer prepares and signs the new executable on the next launch.
        let lcInfoURL = current.appendingPathComponent("LCAppInfo.plist")
        if var lcInfo = NSDictionary(contentsOf: lcInfoURL) as? [String: Any] {
            lcInfo["LCPatchRevision"] = -1
            try writePlist(lcInfo, to: fresh.appendingPathComponent("LCAppInfo.plist"))
            if lcInfo["LCOrignalBundleIdentifier"] != nil, let id = oldInfo["CFBundleIdentifier"] {
                newInfo["CFBundleIdentifier"] = id
            }
        } else {
            // Older LiveContainer kept these notes inside Info.plist itself.
            for (key, value) in oldInfo where key.hasPrefix("LC") { newInfo[key] = value }
            newInfo["LCPatchRevision"] = -1
        }
        try writePlist(newInfo, to: newInfoURL)

        // Anything else LiveContainer left at the top of the app folder.
        let freshNames = Set(try fm.contentsOfDirectory(atPath: fresh.path))
        for name in try fm.contentsOfDirectory(atPath: current.path)
        where name.hasPrefix("LC") && !freshNames.contains(name) {
            try? fm.copyItem(at: current.appendingPathComponent(name), to: fresh.appendingPathComponent(name))
        }

        // Swap. The running copy keeps working from memory until TagLens restarts.
        let previous = work.appendingPathComponent("previous.app")
        try fm.moveItem(at: current, to: previous)
        do {
            try fm.moveItem(at: fresh, to: current)
        } catch {
            try? fm.moveItem(at: previous, to: current)
            throw error
        }
    }

    nonisolated private static func writePlist(_ dict: [String: Any], to url: URL) throws {
        let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
        try data.write(to: url, options: .atomic)
    }

    nonisolated private static func removeLeftovers() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        guard let names = try? fm.contentsOfDirectory(atPath: tmp.path) else { return }
        for name in names where name.hasPrefix("TagLensUpdate-") {
            try? fm.removeItem(at: tmp.appendingPathComponent(name))
        }
    }

    /// Outside LiveContainer (or if the in-place install fails): open a handoff page in Safari and quit,
    /// so `livecontainer://install` reaches a LiveContainer with nothing running.
    func handOffThroughSafari(_ ipa: URL? = nil) {
        guard let ipa = ipa ?? latestIPA else { return }
        var components = URLComponents(string: "https://seifonyx.github.io/TagLens/update/")!
        components.queryItems = [
            URLQueryItem(name: "ipa", value: ipa.absoluteString),
            URLQueryItem(name: "v", value: latestName?.replacingOccurrences(of: "TagLens ", with: "v") ?? ""),
        ]
        guard let page = components.url else { return }
        UIApplication.shared.open(page) { opened in
            guard opened else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { exit(0) }
        }
    }

    /// Opens the TagLens source in LiveContainer's Sources tab.
    func addSourceToLiveContainer() {
        let encoded = Self.sourceURL.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? Self.sourceURL
        guard let target = URL(string: "livecontainer://source?url=\(encoded)") else { return }
        UIApplication.shared.open(target) { opened in
            if !opened { UIApplication.shared.open(Self.releasesPage) }
        }
    }

    /// Release notes without git trailers such as "Co-Authored-By".
    static func cleanNotes(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let lines = raw.components(separatedBy: .newlines)
            .filter { !$0.lowercased().hasPrefix("co-authored-by:") }
        let text = lines.joined(separator: "\n")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}")))
        return text.isEmpty ? nil : text
    }
}

struct UpdateFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
