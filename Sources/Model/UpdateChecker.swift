import Foundation
import UIKit

/// Checks GitHub Releases for a newer build and hands the IPA to LiveContainer to install.
@MainActor
final class UpdateChecker: ObservableObject {
    static let owner = "Seifonyx"
    static let repo = "TagLens"

    static var releasesPage: URL { URL(string: "https://github.com/\(owner)/\(repo)/releases/latest")! }
    static var sourceURL: String { "https://github.com/\(owner)/\(repo)/releases/latest/download/apps.json" }

    @Published private(set) var latestBuild: Int?
    @Published private(set) var latestName: String?
    @Published private(set) var latestNotes: String?
    @Published private(set) var checking = false
    @Published private(set) var lastChecked: Date?
    @Published var error: String?
    @Published var promptUpdate = false

    private var latestIPA: URL?
    @Published private(set) var latestPage: URL?

    let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    let currentBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0

    var updateAvailable: Bool { (latestBuild ?? 0) > currentBuild && latestIPA != nil }

    private struct Release: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let assets: [Asset]
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
        }
    }

    /// `silent`: the automatic launch check. Shows the update prompt at most once per build.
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
            latestIPA = release.assets.first { $0.name.hasSuffix(".ipa") }.flatMap { URL(string: $0.browser_download_url) }
            lastChecked = Date()

            let skipped = UserDefaults.standard.integer(forKey: "skippedBuild")
            if silent, updateAvailable, let latestBuild, latestBuild != skipped {
                promptUpdate = true
            }
        } catch {
            if !silent { self.error = error.localizedDescription }
        }
    }

    func skipThisBuild() {
        if let latestBuild { UserDefaults.standard.set(latestBuild, forKey: "skippedBuild") }
    }

    /// LiveContainer refuses to install while an app is running inside it, and TagLens *is* running
    /// inside it. So: open a small handoff page in Safari, then quit TagLens. The page waits a moment
    /// and opens `livecontainer://install`, which now reaches a LiveContainer with nothing loaded.
    func installUpdate() {
        guard let ipa = latestIPA else { return }
        var components = URLComponents(string: "https://seifonyx.github.io/TagLens/update/")!
        components.queryItems = [
            URLQueryItem(name: "ipa", value: ipa.absoluteString),
            URLQueryItem(name: "v", value: latestName?.replacingOccurrences(of: "TagLens ", with: "v") ?? ""),
        ]
        guard let page = components.url else { return }
        UIApplication.shared.open(page) { opened in
            guard opened else { return }
            // Quit so LiveContainer can install. Data is saved on every change, so nothing is lost.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { exit(0) }
        }
    }

    /// Opens the TagLens source in LiveContainer's Sources tab (same restart rule applies there).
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
