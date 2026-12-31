import Foundation

/// A downloadable asset attached to a GitHub release.
public struct UpdateAsset: Codable, Hashable, Sendable {
    public var name: String
    public var browserDownloadURL: URL
    public var size: Int64?

    public init(name: String, browserDownloadURL: URL, size: Int64? = nil) {
        self.name = name
        self.browserDownloadURL = browserDownloadURL
        self.size = size
    }

    enum CodingKeys: String, CodingKey {
        case name, size
        case browserDownloadURL = "browser_download_url"
    }
}

/// The subset of a GitHub release payload needed by the in-app updater.
public struct UpdateRelease: Codable, Hashable, Sendable {
    public var tagName: String
    public var name: String?
    public var body: String?
    public var htmlURL: URL
    public var publishedAt: String?
    public var assets: [UpdateAsset]

    public init(
        tagName: String,
        name: String? = nil,
        body: String? = nil,
        htmlURL: URL,
        publishedAt: String? = nil,
        assets: [UpdateAsset] = []
    ) {
        self.tagName = tagName
        self.name = name
        self.body = body
        self.htmlURL = htmlURL
        self.publishedAt = publishedAt
        self.assets = assets
    }

    enum CodingKeys: String, CodingKey {
        case name, body, assets
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case publishedAt = "published_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tagName = (try? container.decode(String.self, forKey: .tagName)) ?? ""
        name = try? container.decodeIfPresent(String.self, forKey: .name)
        body = try? container.decodeIfPresent(String.self, forKey: .body)
        htmlURL = (try? container.decode(URL.self, forKey: .htmlURL)) ?? URL(string: "https://github.com")!
        publishedAt = try? container.decodeIfPresent(String.self, forKey: .publishedAt)
        assets = (try? container.decodeIfPresent([UpdateAsset].self, forKey: .assets)) ?? []
    }

    /// Version without a leading `v`, e.g. `0.6.0`.
    public var version: String {
        tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName
    }

    public var displayName: String {
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? version : trimmed
    }

    /// Short plain-text description, collapsed to a single line.
    public var summary: String {
        let raw = (body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return "A new version of Dark Matter is available." }
        let paragraphs = raw.components(separatedBy: "\n\n")
        let cleaned = (paragraphs.first ?? raw)
            .components(separatedBy: .newlines)
            .map { line -> String in
                var value = line.trimmingCharacters(in: .whitespaces)
                while value.hasPrefix("#") { value.removeFirst() }
                value = value.trimmingCharacters(in: .whitespaces)
                if value.hasPrefix("- ") || value.hasPrefix("* ") { value.removeFirst(2) }
                return value
            }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count <= 260 { return cleaned }
        return String(cleaned.prefix(257)) + "…"
    }

    /// Prefer the macOS zip asset produced by the release workflow.
    public var macZipAsset: UpdateAsset? {
        let zips = assets.filter { $0.name.lowercased().hasSuffix(".zip") }
        return zips.first { $0.name.lowercased().contains("macos") } ?? zips.first
    }

    public var checksumAsset: UpdateAsset? {
        assets.first { $0.name.lowercased().hasSuffix(".sha256") && $0.name.lowercased().contains("macos") }
            ?? assets.first { $0.name.lowercased().hasSuffix(".sha256") }
    }
}

/// Minimal semantic-version comparison for release tags such as `v0.6.0`.
public enum SemanticVersion {
    public static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = numbers(lhs)
        let right = numbers(rhs)
        let count = max(left.count, right.count)
        for index in 0..<count {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a < b { return .orderedAscending }
            if a > b { return .orderedDescending }
        }
        return .orderedSame
    }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        compare(candidate, current) == .orderedDescending
    }

    private static func numbers(_ raw: String) -> [Int] {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("v") || value.hasPrefix("V") { value.removeFirst() }
        let core = value.split(separator: "-").first.map(String.init) ?? value
        return core.split(separator: ".").map { part in
            Int(part.prefix { $0.isNumber }) ?? 0
        }
    }
}

/// Decodes GitHub's `/repos/:owner/:repo/releases/latest` response.
public enum UpdateChecker {
    public static func release(from data: Data) throws -> UpdateRelease {
        try JSONDecoder().decode(UpdateRelease.self, from: data)
    }

    public static func isUpdate(_ release: UpdateRelease, newerThan currentVersion: String) -> Bool {
        guard !release.version.isEmpty else { return false }
        return SemanticVersion.isNewer(release.version, than: currentVersion)
    }
}


public enum InstallationChannel: String, Sendable, Equatable {
    case standalone
    case homebrew
}

public enum InstallationChannelDetector {
    public static let defaultCaskroomDirectories = [
        "/opt/homebrew/Caskroom/dark-matter",
        "/usr/local/Caskroom/dark-matter",
    ]

    public static func detect(
        bundlePath: String,
        resolvedBundlePath: String? = nil,
        caskroomDirectories: [String]? = nil,
        fileManager: FileManager = .default
    ) -> InstallationChannel {
        let resolved = resolvedBundlePath ?? URL(fileURLWithPath: bundlePath).resolvingSymlinksInPath().path
        for path in [bundlePath, resolved] where path.lowercased().contains("/caskroom/") {
            return .homebrew
        }
        let directories = caskroomDirectories ?? defaultCaskroomDirectories
        if directories.contains(where: { fileManager.fileExists(atPath: $0) }) {
            return .homebrew
        }
        return .standalone
    }
}
