import AppKit
import CryptoKit
import DarkMatterCore
import Foundation

/// Handles checking for new releases, downloading and staging updates, and remembering
/// changelog state between launches.
@MainActor
final class UpdateManager: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available
        case downloading
        case verifying
        case installing
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var availableRelease: UpdateRelease?
    @Published var showUpdateBanner = false
    @Published var showWhatsNew = false
    @Published private(set) var whatsNewRelease: UpdateRelease?
    @Published private(set) var lastChangelog: UpdateRelease?
    @Published private(set) var downloadProgress: Double = 0
    @Published private(set) var lastCheckedAt: Date?
    @Published private(set) var lastError: String?

    private enum Keys {
        static let lastCheck = "dm.update.lastCheckDate"
        static let lastNotified = "dm.update.lastNotifiedVersion"
        static let skipped = "dm.update.skippedVersion"
        static let pendingChangelog = "dm.update.pendingChangelog"
        static let lastChangelog = "dm.update.lastChangelog"
        static let feedOverride = "dm.update.feedURL"
    }


    let installationChannel: InstallationChannel

    var isHomebrewManaged: Bool { installationChannel == .homebrew }
    static let homebrewCaskToken = "dark-matter"
    var homebrewUpgradeCommand: String { "brew upgrade --cask \(Self.homebrewCaskToken)" }
    @Published private(set) var copiedHomebrewCommand = false

    init(installationChannel: InstallationChannel? = nil) {
        self.installationChannel = installationChannel ?? InstallationChannelDetector.detect(
            bundlePath: Bundle.main.bundleURL.path,
            resolvedBundlePath: Bundle.main.bundleURL.resolvingSymlinksInPath().path
        )
        super.init()
    }

    private let defaults = UserDefaults.standard
    private let checkInterval: TimeInterval = 6 * 60 * 60
    private var started = false
    private var pollTask: Task<Void, Never>?
    private var downloader: UpdateDownloader?

    private var feedURL: URL {
        if let override = ProcessInfo.processInfo.environment["DM_UPDATE_FEED_URL"],
           let url = URL(string: override) {
            return url
        }
        if let override = defaults.string(forKey: Keys.feedOverride),
           let url = URL(string: override) {
            return url
        }
        return URL(string: "https://api.github.com/repos/hamed-iam/darkmatter/releases/latest")!
    }

    var statusText: String {
        switch phase {
        case .idle:
            return lastError ?? "Updates are checked automatically in the background."
        case .checking:
            return "Checking for updates…"
        case .upToDate:
            return "You’re running the latest version."
        case .available:
            if let release = availableRelease {
                return "Dark Matter \(release.version) is available."
            }
            return ""
        case .downloading:
            return "Downloading update… \(Int(downloadProgress * 100))%"
        case .verifying:
            return "Verifying update…"
        case .installing:
            return "Installing update and restarting…"
        case .failed(let message):
            return message
        }
    }

    var isBusy: Bool {
        switch phase {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    var canDownload: Bool {
        if case .available = phase { return availableRelease != nil }
        if case .failed = phase { return availableRelease != nil }
        return false
    }

    /// Starts periodic background checks and consumes any pending post-update changelog.
    func start() {
        guard !started else { return }
        started = true

        if let timestamp = defaults.object(forKey: Keys.lastCheck) as? Double {
            lastCheckedAt = Date(timeIntervalSince1970: timestamp)
        }
        loadLastChangelog()
        consumePendingChangelogIfNeeded()

        let shouldCheck = lastCheckedAt.map { Date().timeIntervalSince($0) >= checkInterval } ?? true
        if shouldCheck {
            Task { await checkForUpdates(manual: false) }
        }

        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6 * 60 * 60))
                guard !Task.isCancelled else { break }
                await self?.checkForUpdates(manual: false)
            }
        }
    }

    func checkForUpdates(manual: Bool) async {
        guard !isBusy else { return }
        phase = .checking
        if manual { lastError = nil }

        do {
            var request = URLRequest(url: feedURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("DarkMatter/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            let release = try UpdateChecker.release(from: data)
            lastCheckedAt = Date()
            defaults.set(lastCheckedAt!.timeIntervalSince1970, forKey: Keys.lastCheck)

            if UpdateChecker.isUpdate(release, newerThan: AppInfo.version) {
                availableRelease = release
                phase = .available
                if isHomebrewManaged, let data = try? JSONEncoder().encode(release) {
                    defaults.set(data, forKey: Keys.pendingChangelog)
                }
                if manual {
                    defaults.set(release.version, forKey: Keys.lastNotified)
                    showUpdateBanner = true
                } else if defaults.string(forKey: Keys.skipped) != release.version,
                          defaults.string(forKey: Keys.lastNotified) != release.version {
                    defaults.set(release.version, forKey: Keys.lastNotified)
                    showUpdateBanner = true
                }
            } else {
                availableRelease = nil
                phase = .upToDate
                showUpdateBanner = false
            }
        } catch {
            let message = "Couldn’t check for updates. \(error.localizedDescription)"
            lastError = message
            phase = manual ? .failed(message) : .idle
        }
    }

    func copyHomebrewUpgradeCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(homebrewUpgradeCommand, forType: .string)
        copiedHomebrewCommand = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            self?.copiedHomebrewCommand = false
        }
    }

    func dismissBanner() {
        showUpdateBanner = false
    }

    func skipCurrentVersion() {
        if let release = availableRelease {
            defaults.set(release.version, forKey: Keys.skipped)
        }
        showUpdateBanner = false
    }

    func downloadButtonTapped() {
        if isHomebrewManaged {
            if availableRelease != nil {
                copyHomebrewUpgradeCommand()
            } else {
                Task { await checkForUpdates(manual: true) }
            }
            return
        }
        if let release = availableRelease {
            Task { await startDownload(release) }
        } else {
            Task { await checkForUpdates(manual: true) }
        }
    }

    func retry() {
        if isHomebrewManaged {
            if availableRelease != nil {
                copyHomebrewUpgradeCommand()
            } else {
                Task { await checkForUpdates(manual: true) }
            }
            return
        }
        if let release = availableRelease {
            Task { await startDownload(release) }
        } else {
            Task { await checkForUpdates(manual: true) }
        }
    }

    func showChangelog() {
        guard let release = lastChangelog ?? whatsNewRelease else { return }
        whatsNewRelease = release
        showWhatsNew = true
    }

    // MARK: - Download & install

    private func startDownload(_ release: UpdateRelease) async {
        if isHomebrewManaged {
            fail("This copy is managed by Homebrew. Update with `\(homebrewUpgradeCommand)`.")
            return
        }
        guard let asset = release.macZipAsset else {
            fail("This release doesn’t include a macOS download.")
            return
        }
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            fail("In-app installation is available when running the packaged Dark Matter app. Open the release page to download this update manually.")
            return
        }
        let target = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: target.deletingLastPathComponent().path) else {
            fail("Dark Matter can’t replace the app in its current location. Move it to Applications or download the update from GitHub.")
            return
        }

        availableRelease = release
        showUpdateBanner = true
        downloadProgress = 0
        lastError = nil
        phase = .downloading

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("DarkMatter-\(release.version)-\(UUID().uuidString).zip")
        let downloader = UpdateDownloader(
            destination: destination,
            onProgress: { [weak self] value in
                Task { @MainActor in self?.downloadProgress = value }
            },
            onFinish: { [weak self] result in
                Task { @MainActor in await self?.handleDownloadResult(result, release: release) }
            }
        )
        self.downloader = downloader
        downloader.start(url: asset.browserDownloadURL)
    }

    private func handleDownloadResult(_ result: Result<URL, Error>, release: UpdateRelease) async {
        switch result {
        case .failure(let error):
            if (error as NSError).code == NSURLErrorCancelled { return }
            fail("Download failed. \(error.localizedDescription)")
            return
        case .success(let zipURL):
            phase = .verifying
            do {
                if let checksumAsset = release.checksumAsset {
                    let expected = try await fetchChecksum(checksumAsset)
                    if !expected.isEmpty {
                        let actual = try sha256Hex(of: zipURL)
                        guard actual.lowercased() == expected.lowercased() else {
                            throw UpdateInstallError.checksumMismatch
                        }
                    }
                }
                let stagedApp = try await unzipAndValidate(zipURL)
                try installAndRelaunch(stagedApp, release: release)
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                fail("Couldn’t install the update. \(message)")
            }
        }
    }

    private func fetchChecksum(_ asset: UpdateAsset) async throws -> String {
        let (data, _) = try await URLSession.shared.data(from: asset.browserDownloadURL)
        let text = String(data: data, encoding: .utf8) ?? ""
        return text.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""
    }

    private func sha256Hex(of url: URL) throws -> String {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func unzipAndValidate(_ zipURL: URL) async throws -> URL {
        let fileManager = FileManager.default
        let staging = fileManager.temporaryDirectory
            .appendingPathComponent("DarkMatterUpdate-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zipURL.path, staging.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateInstallError.unzipFailed }

        let contents = try fileManager.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)
        guard let appURL = contents.first(where: { $0.pathExtension == "app" }) else {
            throw UpdateInstallError.missingApp
        }
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let plist = NSDictionary(contentsOf: plistURL),
              let executable = plist["CFBundleExecutable"] as? String,
              fileManager.isExecutableFile(atPath: appURL.appendingPathComponent("Contents/MacOS/\(executable)").path) else {
            throw UpdateInstallError.invalidApp
        }
        return appURL
    }

    private func installAndRelaunch(_ stagedApp: URL, release: UpdateRelease) throws {
        let target = Bundle.main.bundleURL
        guard target.pathExtension == "app" else { throw UpdateInstallError.notPackagedApp }

        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("darkmatter-update-\(UUID().uuidString).sh")
        let script = """
        #!/bin/sh
        APP_PID="$1"
        TARGET="$2"
        NEW="$3"
        while /bin/kill -0 "$APP_PID" 2>/dev/null; do
            /bin/sleep 0.2
        done
        /bin/rm -rf "$TARGET"
        /usr/bin/ditto "$NEW" "$TARGET"
        /usr/bin/open "$TARGET"
        """
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            scriptURL.path,
            String(ProcessInfo.processInfo.processIdentifier),
            target.path,
            stagedApp.path
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()

        if let data = try? JSONEncoder().encode(release) {
            defaults.set(data, forKey: Keys.pendingChangelog)
        }
        phase = .installing
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            NSApp.terminate(nil)
        }
    }

    private func fail(_ message: String) {
        lastError = message
        phase = .failed(message)
        showUpdateBanner = true
    }

    // MARK: - Changelog persistence

    private func loadLastChangelog() {
        guard let data = defaults.data(forKey: Keys.lastChangelog),
              let release = try? JSONDecoder().decode(UpdateRelease.self, from: data) else {
            return
        }
        lastChangelog = release
    }

    private func consumePendingChangelogIfNeeded() {
        guard let data = defaults.data(forKey: Keys.pendingChangelog),
              let release = try? JSONDecoder().decode(UpdateRelease.self, from: data) else {
            return
        }
        defaults.removeObject(forKey: Keys.pendingChangelog)
        guard SemanticVersion.compare(release.version, AppInfo.version) == .orderedSame else { return }

        lastChangelog = release
        if let encoded = try? JSONEncoder().encode(release) {
            defaults.set(encoded, forKey: Keys.lastChangelog)
        }
        whatsNewRelease = release
        showWhatsNew = true
    }
}

private enum UpdateInstallError: LocalizedError {
    case checksumMismatch
    case unzipFailed
    case missingApp
    case invalidApp
    case notPackagedApp

    var errorDescription: String? {
        switch self {
        case .checksumMismatch:
            return "The downloaded file didn’t match the published checksum."
        case .unzipFailed:
            return "The downloaded archive couldn’t be opened."
        case .missingApp:
            return "The archive didn’t contain a Dark Matter app."
        case .invalidApp:
            return "The downloaded app bundle looks incomplete."
        case .notPackagedApp:
            return "In-app installation needs the packaged Dark Matter.app."
        }
    }
}

/// URLSession delegate used to track download progress without blocking the main actor.
private final class UpdateDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let onProgress: @Sendable (Double) -> Void
    private let onFinish: @Sendable (Result<URL, Error>) -> Void
    private var session: URLSession?
    private let lock = NSLock()
    private var finished = false

    init(
        destination: URL,
        onProgress: @escaping @Sendable (Double) -> Void,
        onFinish: @escaping @Sendable (Result<URL, Error>) -> Void
    ) {
        self.destination = destination
        self.onProgress = onProgress
        self.onFinish = onFinish
    }

    func start(url: URL) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        self.session = session
        var request = URLRequest(url: url)
        request.setValue("DarkMatter/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        session.downloadTask(with: request).resume()
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))))
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            finish(.success(destination))
        } catch {
            finish(.failure(error))
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(.failure(error))
        }
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        lock.unlock()
        session?.finishTasksAndInvalidate()
        session = nil
        onFinish(result)
    }
}
