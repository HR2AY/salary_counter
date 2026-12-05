import Foundation
import SwiftUI
import AppKit

struct AppVersion: Comparable {
    let components: [Int]

    init?(_ text: String) {
        let version = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              parts.compactMap({ Int($0) }).count == parts.count else { return nil }
        components = parts.compactMap { Int($0) } + Array(repeating: 0, count: 3 - parts.count)
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }
}

struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case draft, prerelease, assets
    }

    var version: AppVersion? { AppVersion(tagName) }
    var macDownload: URL? {
        assets.first { asset in
            let name = asset.name.lowercased()
            return name.contains("macos") && name.hasSuffix(".dmg")
                && (name.contains("arm64") || name.contains("universal"))
                && asset.browserDownloadURL.scheme == "https"
                && asset.browserDownloadURL.host == "github.com"
                && asset.browserDownloadURL.path.hasPrefix("/HR2AY/salary_counter/releases/download/")
        }?.browserDownloadURL
    }

    static func latestMacRelease(in releases: [Self]) -> Self? {
        releases.filter { !$0.draft && !$0.prerelease && $0.version != nil && $0.macDownload != nil }
            .max { $0.version! < $1.version! }
    }
}

@MainActor final class UpdateChecker: ObservableObject {
    enum State {
        case idle, checking, current, available(GitHubRelease), failed(String)
    }

    @Published private(set) var state: State = .idle
    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"

    var checking: Bool {
        if case .checking = state { return true }
        return false
    }

    func check() async {
        guard !checking else { return }
        state = .checking
        do {
            let url = URL(string: "https://api.github.com/repos/HR2AY/salary_counter/releases?per_page=100")!
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("PaycheckQuest/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            guard response.statusCode == 200 else {
                throw QuestError(response.statusCode == 403 || response.statusCode == 429
                    ? "GitHub 请求过于频繁，请稍后重试。"
                    : "GitHub 暂时不可用（\(response.statusCode)），请稍后重试。")
            }
            let releases = try JSONDecoder().decode([GitHubRelease].self, from: data)
            guard let current = AppVersion(currentVersion) else { throw QuestError("无法识别当前应用版本。") }
            if let release = GitHubRelease.latestMacRelease(in: releases), let version = release.version, version > current {
                state = .available(release)
            } else {
                // The previous combined Windows/macOS release predates versioned Mac releases.
                guard releases.contains(where: { !$0.draft && !$0.prerelease && $0.macDownload != nil }) else {
                    throw QuestError("仓库中尚无可下载的 macOS 版本。")
                }
                state = .current
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func download(_ release: GitHubRelease) {
        guard let url = release.macDownload else { return }
        if !NSWorkspace.shared.open(url) { state = .failed("无法打开下载链接，请检查默认浏览器。") }
    }
}
