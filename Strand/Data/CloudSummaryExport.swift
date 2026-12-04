import Foundation

/// Personal-trainer fork: keeps `noop-export-latest.zip` up to date in the Backup & Sync folder.
///
/// The file is the same WHOOP-format 4-CSV zip as Settings → Export CSV (`CsvExport.buildArchive`), a few
/// hundred KB, rewritten under one fixed name. Point the Backup & Sync folder at iCloud Drive and a computer
/// reading that cloud folder gets the latest recovery, sleep, strain and workouts with nothing to do on the
/// phone: no export, no cable, no shared Wi-Fi.
///
/// Triggers (all best-effort and throttled): after a strap offload is scored, which on iOS usually happens
/// in the background, as NOOP stays alive as a bluetooth-central; after a deferred re-score; and when the
/// app goes to the background. On by default whenever a Backup & Sync folder is set; the switch on the
/// Backup & Sync screen turns it off.
enum CloudSummaryExport {
    static let fileName = "noop-export-latest.zip"
    private static let disabledKey = "cloudSummary.disabled"
    private static let lastKey = "cloudSummary.lastMs"
    /// At most one rewrite per this interval, unless forced. Offloads land every ~15 minutes while the
    /// strap is in range; the computer reads the file a few times a day, so this keeps the cloud quiet.
    static let minIntervalMs = 20 * 60 * 1000

    @MainActor private static var inFlight = false

    static var enabled: Bool {
        get { !UserDefaults.standard.bool(forKey: disabledKey) }
        set { UserDefaults.standard.set(!newValue, forKey: disabledKey) }
    }

    static var lastWriteMs: Int { UserDefaults.standard.integer(forKey: lastKey) }

    /// Write the summary if it is enabled, a folder is set and the last write is old enough (or `force`).
    /// Returns true when a new file was written.
    @MainActor
    @discardableResult
    static func writeIfEnabled(repo: Repository, force: Bool = false) async -> Bool {
        guard enabled, FolderBackup.hasFolder, !inFlight else { return false }
        let nowMs = Int(Date().timeIntervalSince1970 * 1000.0)
        guard force || nowMs - lastWriteMs >= minIntervalMs else { return false }
        inFlight = true
        defer { inFlight = false }
        guard let zip = try? await CsvExport.buildArchive(repo: repo) else { return false }
        defer { try? FileManager.default.removeItem(at: zip) }
        let ok = FolderBackup.writeFile(zip, named: fileName)
        if ok { UserDefaults.standard.set(nowMs, forKey: lastKey) }
        return ok
    }
}
