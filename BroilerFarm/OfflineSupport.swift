import Foundation
import Network
import CryptoKit
import SwiftUI

// MARK: - Offline mode (Android keeps its own database; the iPhone keeps a copy of what it has read and a queue of what it could not send)
//
// * Every successful GET is saved on the phone. Without a connection the saved copy is used, so the screens still open.
// * A write (daily record, feed, medicine, sale ...) that cannot be sent is put into a queue and sent automatically when the
//   connection comes back. Only writes that are safe to repeat are queued: they carry the id made on the phone
//   (clientLogId, operationId ...), so sending one twice cannot create a duplicate.
// * The saved copy is patched with the queued write, so the new record is visible at once, like in the Android app.

enum OfflineRules {
    struct Rule {
        let method: String
        let pattern: String        // regular expression for the path (without the query)
        let cachePath: String?     // the saved GET that shows the change
        let key: String?           // array inside that GET; nil = the GET itself is the array
        let idField: String
        let remove: Bool
        /// true: only when the request certainly never left the phone (the server may not repeat it safely)
        let strict: Bool
    }

    static let rules: [Rule] = [
        Rule(method: "PUT", pattern: "^/api/daily-log/records$", cachePath: "/api/daily-log", key: "logs", idField: "clientLogId", remove: false, strict: false),
        Rule(method: "PUT", pattern: "^/api/storage/feed-usage$", cachePath: "/api/storage", key: "feedUsage", idField: "clientUsageId", remove: false, strict: false),
        Rule(method: "PUT", pattern: "^/api/storage/feed$", cachePath: "/api/storage", key: "feed", idField: "clientFeedId", remove: false, strict: false),
        Rule(method: "DELETE", pattern: "^/api/storage/feed/[0-9]+$", cachePath: "/api/storage", key: "feed", idField: "clientFeedId", remove: true, strict: false),
        Rule(method: "PUT", pattern: "^/api/storage/pharmacy$", cachePath: "/api/storage", key: "pharmacy", idField: "clientPharmacyId", remove: false, strict: false),
        Rule(method: "DELETE", pattern: "^/api/storage/pharmacy/[0-9]+$", cachePath: "/api/storage", key: "pharmacy", idField: "clientPharmacyId", remove: true, strict: false),
        Rule(method: "POST", pattern: "^/api/v1/flock-states/[^/]+/adjustments$", cachePath: nil, key: nil, idField: "operationId", remove: false, strict: false),
        Rule(method: "PUT", pattern: "^/api/sells$", cachePath: "/api/sells", key: nil, idField: "clientSellId", remove: false, strict: false),
        Rule(method: "PUT", pattern: "^/api/disinfection/records$", cachePath: "/api/disinfection/records", key: nil, idField: "clientDisinfectionId", remove: false, strict: false),
        Rule(method: "PUT", pattern: "^/api/medicine/vaccinations$", cachePath: "/api/medicine/vaccinations", key: nil, idField: "clientVaccinationId", remove: false, strict: false),
        Rule(method: "PUT", pattern: "^/api/medicine/treatments$", cachePath: "/api/medicine/treatments", key: nil, idField: "clientTreatmentId", remove: false, strict: false),
        // The server also takes the used amount out of the stock on these two: repeat only when nothing was sent.
        Rule(method: "POST", pattern: "^/api/medicine/vaccinations/web$", cachePath: "/api/medicine/vaccinations", key: nil, idField: "clientVaccinationId", remove: false, strict: true),
        Rule(method: "POST", pattern: "^/api/medicine/treatments/web$", cachePath: "/api/medicine/treatments", key: nil, idField: "clientTreatmentId", remove: false, strict: true),
        Rule(method: "DELETE", pattern: "^/api/medicine/vaccinations/[0-9]+$", cachePath: "/api/medicine/vaccinations", key: nil, idField: "clientVaccinationId", remove: true, strict: true),
        Rule(method: "DELETE", pattern: "^/api/medicine/treatments/[0-9]+$", cachePath: "/api/medicine/treatments", key: nil, idField: "clientTreatmentId", remove: true, strict: true)
    ]

    static func rule(_ method: String, _ path: String) -> Rule? {
        let clean = String(path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        return rules.first { $0.method == method && clean.range(of: $0.pattern, options: .regularExpression) != nil }
    }
}

// MARK: - Saved copy of the data

final class OfflineCache: @unchecked Sendable {
    static let shared = OfflineCache()

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "bfm.offline.cache", qos: .utility)
    private let directory: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        directory = base.appendingPathComponent("offline-cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func file(_ workspace: String?, _ path: String) -> URL {
        let digest = SHA256.hash(data: Data(((workspace ?? "-") + "|" + path).utf8))
        return directory.appendingPathComponent(digest.map { String(format: "%02x", $0) }.joined() + ".json")
    }

    func save(_ data: Data, workspace: String?, path: String) {
        let url = file(workspace, path)
        queue.async { [lock] in
            lock.lock()
            defer { lock.unlock() }
            try? data.write(to: url, options: .atomic)
        }
    }

    func load(workspace: String?, path: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return try? Data(contentsOf: file(workspace, path))
    }

    /// Replaces the saved copy (used when a queued write is added to it).
    func replace(_ data: Data, workspace: String?, path: String) {
        lock.lock()
        defer { lock.unlock() }
        try? data.write(to: file(workspace, path), options: .atomic)
    }

    func wipe() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
}

// MARK: - Queue of writes that waited for the connection

struct OfflineItem: Codable, Identifiable {
    let id: String
    let method: String
    let path: String
    let body: Data?
    let includeWorkspace: Bool
    let workspaceId: String?
    let createdAt: Date
}

final class OfflineQueue: @unchecked Sendable {
    static let shared = OfflineQueue()

    private let lock = NSLock()
    private let url: URL
    private var items: [OfflineItem] = []

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appendingPathComponent("offline-queue.json")
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([OfflineItem].self, from: data) {
            items = saved
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: url, options: .atomic)
        }
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return items.count
    }

    func add(_ item: OfflineItem) {
        lock.lock()
        defer { lock.unlock() }
        items.append(item)
        persist()
    }

    func first() -> OfflineItem? {
        lock.lock()
        defer { lock.unlock() }
        return items.first
    }

    func remove(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        items.removeAll { $0.id == id }
        persist()
    }

    func wipe() {
        lock.lock()
        defer { lock.unlock() }
        items = []
        persist()
    }
}

// MARK: - State shown in the bar

@MainActor
final class OfflineStatus: ObservableObject {
    static let shared = OfflineStatus()

    @Published var online = true
    @Published var pending = 0
    @Published var syncing = false
    /// Writes the server refused when they were finally sent (for example the stock was no longer enough).
    @Published var rejected = 0
}

// MARK: - Engine

enum Offline {
    private static let monitor = NWPathMonitor()
    private static var started = false
    private static var flushing = false
    private static let flushLock = NSLock()
    private static weak var api: ApiClient?

    static let synced = Notification.Name("bfm.offline.synced")

    static func attach(_ client: ApiClient) {
        api = client
    }

    static func start() {
        if started { return }
        started = true
        publishPending()
        monitor.pathUpdateHandler = { path in
            let ok = path.status == .satisfied
            Task { @MainActor in OfflineStatus.shared.online = ok }
            if ok { Task { await api?.flushQueue() } }
        }
        monitor.start(queue: DispatchQueue(label: "bfm.offline.monitor"))
    }

    /// On sign-out the saved copy of the data is removed from the phone. Writes that still wait stay in the queue and
    /// are sent after the next sign-in, so nothing typed offline is lost.
    static func wipe() {
        OfflineCache.shared.wipe()
        Task { @MainActor in OfflineStatus.shared.rejected = 0 }
    }

    static func publishPending() {
        let n = OfflineQueue.shared.count
        Task { @MainActor in OfflineStatus.shared.pending = n }
    }

    static func markOnline(_ ok: Bool) {
        Task { @MainActor in OfflineStatus.shared.online = ok }
    }

    /// The request did not reach the server (no network, host unreachable, the token could not be renewed).
    static func isTransport(_ error: Error, certainlyNotSent: Bool = false) -> Bool {
        if let failure = error as? AuthFailure, case .network = failure { return true }
        guard let url = error as? URLError else { return false }
        let certain: Set<URLError.Code> = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff,
                                           .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .callIsActive]
        if certain.contains(url.code) { return true }
        if certainlyNotSent { return false }
        return [.timedOut, .networkConnectionLost, .secureConnectionFailed].contains(url.code)
    }

    // MARK: saved copy patched with a queued write

    static func patch(_ cached: Data, rule: OfflineRules.Rule, path: String, body: Data?) -> Data? {
        guard var root = try? JSONSerialization.jsonObject(with: cached) else { return nil }

        func same(_ a: Any?, _ b: Any?) -> Bool {
            guard let a, let b else { return false }
            return "\(a)" == "\(b)"
        }

        func apply(_ array: [Any]) -> [Any]? {
            var list = array
            if rule.remove {
                let id = path.split(separator: "?").first.flatMap { $0.split(separator: "/").last }.map(String.init)
                list.removeAll { same(($0 as? [String: Any])?[rule.idField], id) }
                return list
            }
            guard let body, let dict = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { return nil }
            if let index = list.firstIndex(where: { same(($0 as? [String: Any])?[rule.idField], dict[rule.idField]) }) {
                var merged = (list[index] as? [String: Any]) ?? [:]
                for (k, v) in dict { merged[k] = v }
                list[index] = merged
            } else {
                list.append(dict)
            }
            return list
        }

        if let key = rule.key {
            guard var object = root as? [String: Any], let list = apply(object[key] as? [Any] ?? []) else { return nil }
            object[key] = list
            root = object
        } else {
            guard let array = root as? [Any], let list = apply(array) else { return nil }
            root = list
        }
        return try? JSONSerialization.data(withJSONObject: root)
    }

    static func enqueue(method: String, path: String, body: Data?, includeWorkspace: Bool, workspaceId: String?, rule: OfflineRules.Rule) {
        OfflineQueue.shared.add(OfflineItem(id: UUID().uuidString, method: method, path: path, body: body,
                                            includeWorkspace: includeWorkspace, workspaceId: workspaceId, createdAt: Date()))
        if let cachePath = rule.cachePath,
           let cached = OfflineCache.shared.load(workspace: includeWorkspace ? workspaceId : nil, path: cachePath),
           let patched = patch(cached, rule: rule, path: path, body: body) {
            OfflineCache.shared.replace(patched, workspace: includeWorkspace ? workspaceId : nil, path: cachePath)
        }
        markOnline(false)
        publishPending()
    }

    // MARK: sending the queue

    static func beginFlush() -> Bool {
        flushLock.lock()
        defer { flushLock.unlock() }
        if flushing { return false }
        flushing = true
        return true
    }

    static func endFlush() {
        flushLock.lock()
        flushing = false
        flushLock.unlock()
    }
}

extension ApiClient {
    /// Sends the waiting writes one after another, in the order they were made.
    func flushQueue() async {
        if OfflineQueue.shared.count == 0 || !Offline.beginFlush() { return }
        await MainActor.run { OfflineStatus.shared.syncing = true }
        var sent = 0
        var refused = 0

        while let item = OfflineQueue.shared.first() {
            do {
                _ = try await rawSend(item.method, item.path, body: item.body,
                                      includeWorkspace: item.includeWorkspace, workspaceOverride: item.workspaceId)
                OfflineQueue.shared.remove(item.id)
                sent += 1
            } catch let error as ApiError {
                // Session or server trouble: keep the item and try again later.
                if error.status == 401 || error.status == 403 || error.status >= 500 || error.status == 408 || error.status == 429 { break }
                // Refused for good (validation, a record that no longer exists ...): do not block the rest.
                OfflineQueue.shared.remove(item.id)
                refused += 1
            } catch {
                Offline.markOnline(false)
                break
            }
        }

        Offline.endFlush()
        Offline.publishPending()
        let rejectedNow = refused
        await MainActor.run {
            OfflineStatus.shared.syncing = false
            OfflineStatus.shared.rejected += rejectedNow
            if sent > 0 || rejectedNow > 0 { OfflineStatus.shared.online = true }
        }
        if sent > 0 || refused > 0 {
            NotificationCenter.default.post(name: Offline.synced, object: nil)
        }
    }
}

// MARK: - Bar on top of every screen

struct OfflineBar: View {
    @ObservedObject private var status = OfflineStatus.shared
    @EnvironmentObject private var store: FarmStore

    private var message: String? {
        if status.rejected > 0 { return PX.f("p22_rejected", status.rejected) }
        if status.syncing && status.pending > 0 { return PX.f("p22_syncing", status.pending) }
        if !status.online {
            return status.pending > 0 ? PX.f("p22_offline_pending", status.pending) : PX.t("p22_offline")
        }
        if status.pending > 0 { return PX.f("p22_pending", status.pending) }
        return nil
    }

    var body: some View {
        if let message {
            HStack(spacing: 10) {
                Image(systemName: status.online ? "arrow.triangle.2.circlepath" : "wifi.slash")
                    .font(.system(size: 14, weight: .bold))
                Text(message)
                    .font(.system(size: 12.5, weight: .semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if status.rejected > 0 {
                    Button(PX.t("p22_ok")) { status.rejected = 0 }
                        .font(.system(size: 13, weight: .bold))
                } else if status.online && status.pending > 0 && !status.syncing {
                    Button(PX.t("p22_send_now")) { Task { await store.api.flushQueue() } }
                        .font(.system(size: 13, weight: .bold))
                }
            }
            .foregroundColor(Color(hex: 0x5B3A00))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0xFFE9B3))
        }
    }
}
