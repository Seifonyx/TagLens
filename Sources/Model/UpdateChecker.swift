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
            latestNotes = release.body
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

    /// Asks LiveContainer to download and install the new IPA over the current one.
    func installUpdate() {
        guard let ipa = latestIPA else { return }
        open(livecontainer: "install", url: ipa.absoluteString)
    }

    /// Adds TagLens's release feed to LiveContainer's Sources tab.
    func addSourceToLiveContainer() {
        open(livecontainer: "source", url: Self.sourceURL)
    }

    private func open(livecontainer host: String, url: String) {
        let encoded = url.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? url
        guard let target = URL(string: "livecontainer://\(host)?url=\(encoded)") else { return }
        let fallback = latestPage ?? Self.releasesPage
        UIApplication.shared.open(target) { opened in
            if !opened { UIApplication.shared.open(fallback) }
        }
    }
}
