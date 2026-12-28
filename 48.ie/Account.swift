import Foundation
import Observation
import Security
import PDFKit

private struct SavedSession: Codable {
    var profileID: String? = nil
    var email: String? = nil
    let token: String
    let balance: Balance?
    let updated: Date?
}

private enum SessionStore {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Bundle.main.bundleIdentifier ?? "48.ie",
            kSecAttrAccount as String: "My48 session"
        ]
    }

    static func load() throws -> [SavedSession] {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let data = item as? Data else { throw StoreError.unavailable }
        return try decode(data)
    }

    static func decode(_ data: Data) throws -> [SavedSession] {
        guard let token = String(data: data, encoding: .utf8), !token.isEmpty else {
            throw StoreError.unavailable
        }
        if token.hasPrefix("[") {
            return try JSONDecoder().decode([SavedSession].self, from: data)
        }
        if token.hasPrefix("{") {
            return [try JSONDecoder().decode(SavedSession.self, from: data)]
        }
        // Older installations stored the session token alone.
        return [SavedSession(token: token, balance: nil, updated: nil)]
    }

    static func save(_ session: [SavedSession]) throws {
        if session.isEmpty { try remove(); return }
        let data = try JSONEncoder().encode(session)
        let value = [kSecValueData as String: data]
        var item = query
        item[kSecValueData as String] = data
        var status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        }
        guard status == errSecSuccess else { throw StoreError.unavailable }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw StoreError.unavailable
        }
    }

    private enum StoreError: Error { case unavailable }
}

struct Balance: Codable {
    let main, leftData, maxData, usedData, leftFupData, carryoverData: Double?
    let maxFupData, usedFupData: Double?
    let leftMinutes, leftMobileMinutes, daysLeft: Int?

    func dailyBudget(_ remaining: Double?) -> Double? {
        guard let remaining, remaining >= 0, let daysLeft, daysLeft >= 0 else { return nil }
        return remaining / Double(max(1, daysLeft))
    }
    let leftText, currentMembership, expiryDate: String?
    let isUnlimited, recurrenceEnabled: Bool?
}

private struct Login: Decodable {
    let sessionToken: String?
    let isTrusted: Bool?
}

private enum APIError: Error {
    case unauthorized, rejected, invalid
    case missingAppKey, unknownClient
    case response(Int, String?)
    case missingSession
}

// A local extension can supply the identifier. Public checkouts use the environment.
protocol ClientConfiguration {
    static var clientID: String { get }
}

extension ClientConfiguration {
    static var clientID: String { "" }
}

enum LocalConfiguration: ClientConfiguration {}

private struct My48 {
    private let session = URLSession(configuration: .ephemeral)
    private static let appKey: String = {
        if let override = ProcessInfo.processInfo.environment["MY48_APP_KEY"]?
            .trimmingCharacters(in: .whitespacesAndNewlines), !override.isEmpty {
            return override
        }
        return LocalConfiguration.clientID
    }()

    func usageHistory(token: String) async throws -> UsageReport.Summary {
        guard let url = URL(string: "https://m.48.ie/ws/panda/protected/users/usage-history") else {
            throw APIError.invalid
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue(token, forHTTPHeaderField: "session-token")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalid }
        try Self.validate(data, status: http.statusCode)
        return try UsageReport.Summary(JSONDecoder().decode(UsageReport.self, from: data))
    }

    func post(_ path: String, _ fields: [String: Any]) async throws -> Data {
        guard let url = URL(string: "https://m.48.ie/ws/" + path) else { throw APIError.invalid }
        var body: [String: Any] = fields
        if path.hasPrefix("v1/") {
            let appKey = Self.appKey
            guard !appKey.isEmpty else { throw APIError.missingAppKey }
            // The API uses the patch component of 5.2.5, not the package build ID.
            let os = ProcessInfo.processInfo.operatingSystemVersion
            body["VersionInfo"] = [
                "AppKey": appKey, "BuildVersionNumber": 5, "MajorVersionNumber": 5,
                "MinorVersionNumber": 2, "OperatingSystem": "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
                "Platform": "Mac", "UserAgent": ""
            ]
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalid }
        try Self.validate(data, status: http.statusCode, isBalance: path == "v1/http/GetCurrentBalance")
        return data
    }

    static func validate(_ data: Data, status: Int, isBalance: Bool = false) throws {
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let fault = object?["FaultCode"]
        if fault as? String == "1003" || fault as? Int == 1003 {
            throw APIError.unknownClient
        }
        if isBalance && [401, 403].contains(status) {
            throw APIError.unauthorized
        }
        let code = (object?["ErrorCode"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let failed = object?["success"] as? Bool == false || object?["errors"] as? Bool == true
        if !(200..<300).contains(status) || failed || (code != nil && code != "" && code != "0") {
            // Show only the API's designated message, never the raw response or request URL.
            let detail = (object?["Message"] ?? object?["message"]) as? String
            throw APIError.response(status, detail.map { String($0.prefix(180)) })
        }
        if !data.isEmpty && object == nil { throw APIError.invalid }
    }

    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .custom { keys in
            let key = keys.last?.stringValue ?? ""
            return Field(stringValue: key.prefix(1).lowercased() + key.dropFirst())
        }
        return try decoder.decode(type, from: data)
    }

    private struct Field: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

enum BalanceRefresh: Int {
    case adaptive = -1, manual = 0, minute = 1, five = 5, ten = 10, fifteen = 15, thirty = 30, hourly = 60

    func interval(visible: Bool, activeUsage: Bool, failures: Int) -> TimeInterval? {
        guard self != .manual else { return nil }
        let minutes = self == .adaptive ? (visible ? 1 : (activeUsage ? 5 : 30)) : rawValue
        let retry = failures > 0 ? min(60, 5 << min(failures - 1, 4)) : 0
        return TimeInterval(max(minutes, retry) * 60)
    }
}

@Observable @MainActor
final class Account {
    enum Phase { case login, verification, dashboard }
    private var api = My48()
    private let mfa = "panda/public/users/generate-mfa-code"
    private var token = ""
    var email = ""
    var password = ""
    var code = ""
    private(set) var phase = Phase.login
    private(set) var busy = false
    private(set) var message: LocalizedStringResource?
    private(set) var balance: Balance?
    // Every path assigns `balance` before `updated`, so this keeps the widget current
    // after sign-in, refresh, restore, account switches and sign-out.
    private(set) var updated: Date? {
        didSet { publishWidget() }
    }

    private func publishWidget() {
        WidgetSync.publish(balance, vault: extras?.vaultData, abroad: isRoaming, updated: updated)
    }

    // Vault, add-ons, queued plan and allowances. These load after the balance, so update the widget again.
    private(set) var extras: PlanExtras? {
        didSet { publishWidget() }
    }
    @ObservationIgnored private var extrasTask: Task<Void, Never>?
    private var extrasLoaded: Date?
    private(set) var changingRenewal = false

    /// Loads `GetFlexiData` at most every five minutes unless forced. Failures are silent:
    /// the dashboard simply leaves out the extra rows.
    private func refreshExtras(force: Bool = false) {
        guard phase == .dashboard, !token.isEmpty else { return }
        if !force, let extrasLoaded, extrasLoaded.timeIntervalSinceNow > -300 { return }
        extrasTask?.cancel()
        extrasTask = Task { [weak self, api, token] in
            guard let data = try? await api.post("v1/http/GetFlexiData", ["SessionToken": token]),
                  let result = try? api.decode(PlanExtras.self, from: data),
                  !Task.isCancelled, let self, self.token == token else { return }
            self.extras = result
            self.extrasLoaded = .now
        }
    }

    /// Turns plan auto-renewal on or off, then refreshes so the dashboard shows the server's state.
    func setAutoRenew(_ enabled: Bool) {
        guard phase == .dashboard, !busy, !changingRenewal else { return }
        changingRenewal = true
        message = nil
        let session = token
        Task {
            do {
                _ = try await api.post("v1/http/SetRecurrence",
                                       ["SessionToken": session, "RecurrenceEnabled": enabled])
                guard token == session else { return }
                changingRenewal = false
                extrasLoaded = nil
                submit()
            } catch {
                guard token == session else { return }
                changingRenewal = false
                if case APIError.response(_, let detail?) = error, !detail.isEmpty {
                    message = "\(detail)"
                } else {
                    message = "Couldn’t change auto-renew. Try again later."
                }
            }
        }
    }

    // The usage report decides whether you're abroad, which the Roaming widget shows.
    private(set) var report: UsageReport.Summary? {
        didSet { publishWidget() }
    }
    private(set) var historyFailed = false
    @ObservationIgnored private var historyTask: Task<Void, Never>?

    private(set) var loadingHistory = false

    private func refreshHistory() {
        guard phase == .dashboard, !token.isEmpty, !loadingHistory else { return }
        loadingHistory = true
        historyTask?.cancel()
        historyFailed = false
        historyTask = Task { [weak self, api, token] in
            do {
                let result = try await api.usageHistory(token: token)
                guard !Task.isCancelled else { return }
                self?.report = result
                self?.loadingHistory = false
            } catch {
                if !Task.isCancelled {
                    self?.historyFailed = true
                    self?.loadingHistory = false
                }
            }
        }
    }

    private(set) var history = UsageHistory()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    private var visibleDashboards = Set<UUID>()
    private var lastAttempt: Date?
    private var dataChanged = false
    private var failures = 0
    var refreshMode = (UserDefaults.standard.object(forKey: "balanceRefresh") as? Int)
        .flatMap(BalanceRefresh.init(rawValue:)) ?? .adaptive {
        didSet {
            UserDefaults.standard.set(refreshMode.rawValue, forKey: "balanceRefresh")
            scheduleRefresh()
        }
    }

    func setDashboard(_ id: UUID, visible: Bool) {
        if visible { visibleDashboards.insert(id) } else { visibleDashboards.remove(id) }
        if refreshMode == .adaptive { scheduleRefresh() }
    }

    private func scheduleRefresh() {
        refreshTask?.cancel()
        guard phase == .dashboard, !busy,
              let interval = refreshMode.interval(
                visible: !visibleDashboards.isEmpty,
                activeUsage: dataChanged || (balance?.fraction ?? 1) <= 0.1,
                failures: failures
              ) else { return }
        // Opening a window or changing the interval must not reset the countdown.
        let elapsed = max(0, -(lastAttempt ?? updated ?? .distantPast).timeIntervalSinceNow)
        let delay = max(0, interval - elapsed)
        refreshTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self, self.phase == .dashboard else { return }
                self.submit()
            } catch { return }
        }
    }

    func checkAlerts() async {
        guard UserDefaults.standard.bool(forKey: "balanceAlerts"), let balance else { return }
        let session = token
        do {
            let threshold = BalanceAlerts.threshold
            if let fraction = balance.fraction {
                let sentAt = history.lowSentThreshold ?? (history.lowSent ? 10 : nil)
                if fraction > Double(threshold) / 100, sentAt != nil {
                    // A top-up lifted the balance back above the level, so the alert can fire again.
                    history.lowSentThreshold = nil
                    history.lowSent = false
                    history.save(for: profileID)
                } else if fraction <= Double(threshold) / 100, sentAt.map({ threshold < $0 }) ?? true {
                    // Fires once per level; choosing a lower level later allows one more alert.
                    try await BalanceAlerts.send(
                        String(localized: "You have \(threshold)% or less of your data left."),
                        id: "low-\(profileID)")
                    guard session == token else { return }
                    history.lowSentThreshold = threshold
                    history.lowSent = true
                    history.save(for: profileID)
                }
            }
            if BalanceAlerts.budgetEnabled, balance.isUnlimited != true, let left = balance.leftData {
                let today = Calendar.current.startOfDay(for: .now)
                let used = history.usage(on: today)
                // Today's budget is what remained at the start of the day spread over the days left.
                if used > 0, history.budgetSentDay != today,
                   let budget = balance.dailyBudget(left + used), used > budget {
                    try await BalanceAlerts.send(
                        String(localized: "You’ve used \(dataSize(used)) today, over your daily budget of \(dataSize(budget))."),
                        id: "budget-\(profileID)")
                    guard session == token else { return }
                    history.budgetSentDay = today
                    history.save(for: profileID)
                }
            }
            if let days = balance.daysLeft, (0...2).contains(days), !history.expirySent {
                let body = balance.recurrenceEnabled == true
                    ? String(localized: "Your plan renews within two days.")
                    : String(localized: "Your plan expires within two days.")
                try await BalanceAlerts.send(body, id: "expiry-\(profileID)")
                guard session == token else { return }
                history.expirySent = true
                history.save(for: profileID)
            }
        } catch {
            if session == token { message = "Couldn’t send a balance alert. Check Notifications in System Settings." }
        }
    }

    private(set) var cached = false

    static let shared = Account()
    private var sessions: [SavedSession] = []
    private var storageUnavailable = false
    private(set) var profileID = UUID().uuidString

    struct Profile: Identifiable {
        let id: String
        let name: String
    }

    var profiles: [Profile] {
        sessions.map { Profile(id: $0.profileID ?? "legacy", name: $0.email ?? String(localized: "Original account")) }
    }

    var isRoaming: Bool {
        report?.hasRecentRoaming() == true
    }

    private init() {
        do {
            sessions = try SessionStore.load()
            if let saved = sessions.first { restore(saved) }
        } catch {
            storageUnavailable = true
            message = "Couldn’t read the saved accounts from Keychain."
        }
    }

    private func restore(_ saved: SavedSession) {
        profileID = saved.profileID ?? "legacy"
        history = UsageHistory.load(for: profileID)
        token = saved.token
        email = saved.email ?? ""
        balance = saved.balance
        updated = saved.updated
        cached = balance != nil
        phase = .dashboard
        if refreshMode != .manual || balance == nil { submit() }
    }

    private func reset() {
        refreshTask?.cancel()
        lastAttempt = nil
        dataChanged = false
        failures = 0
        historyTask?.cancel()
        loadingHistory = false
        report = nil
        historyFailed = false
        extrasTask?.cancel()
        extras = nil
        extrasLoaded = nil
        changingRenewal = false
        history = UsageHistory()
        profileID = UUID().uuidString
        cached = false
        invoice = nil
        api = My48()
        token = ""
        email = ""
        password = ""
        code = ""
        balance = nil
        updated = nil
        message = nil
        phase = .login
    }

    func addAccount() {
        guard !busy else { return }
        reset()
    }

    func switchAccount(to id: String) {
        guard !busy, id != profileID,
              let index = sessions.firstIndex(where: { ($0.profileID ?? "legacy") == id }) else { return }
        var reordered = sessions
        let next = reordered.remove(at: index)
        reordered.insert(next, at: 0)
        do {
            try SessionStore.save(reordered)
            sessions = reordered
            reset()
            restore(next)
        } catch {
            message = "Couldn’t switch accounts in Keychain."
        }
    }

    func signOut() {
        guard !busy else { return }
        if phase == .dashboard {
            let remaining = sessions.filter { ($0.profileID ?? "legacy") != profileID }
            do {
                try SessionStore.save(remaining)
                sessions = remaining
                UsageHistory.clear(for: profileID)
            } catch {
                message = "Couldn’t remove this account from Keychain."
                return
            }
        }
        reset()
        if let next = sessions.first { restore(next) }
    }

    func submit(resend: Bool = false) {
        guard !busy else { return }
        refreshTask?.cancel()
        busy = true
        message = nil
        let submittingProfile = profileID
        Task {
            defer {
                if profileID == submittingProfile { busy = false }
                if profileID == submittingProfile && phase == .dashboard {
                    lastAttempt = .now
                    scheduleRefresh()
                }
            }
            do {
                switch phase {
                case .login:
                    if storageUnavailable {
                        sessions = try SessionStore.load()
                        storageUnavailable = false
                    }
                    email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                    if sessions.contains(where: { $0.email?.lowercased() == email.lowercased() }) {
                        password = ""
                        message = "This account is already saved. Select it from Accounts."
                        return
                    }
                    let credentials = ["Username": email, "Password": password, "TrustedToken": ""]
                    password = ""
                    let data = try await api.post("v1/http/Login", credentials)
                    let login = try api.decode(Login.self, from: data)
                    guard let session = login.sessionToken, !session.isEmpty else {
                        throw APIError.missingSession
                    }
                    token = session
                    if login.isTrusted == false {
                        phase = .verification
                        try await sendCode()
                        return
                    }
                case .verification:
                    if resend {
                        try await sendCode()
                        return
                    }
                    guard !code.isEmpty, code.allSatisfy({ $0.isLetter || $0.isNumber }),
                          let encoded = code.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
                    else { throw APIError.rejected }
                    // Verification confirms the original session. Device trust is separate.
                    _ = try await api.post("\(mfa)/verify/\(encoded)?force=false", ["email": email])
                    code = ""
                case .dashboard:
                    break
                }
                phase = .dashboard
                failures += 1
                let data = try await api.post("v1/http/GetCurrentBalance", ["SessionToken": token])
                let result = try api.decode(Balance.self, from: data)
                guard result.main != nil || result.leftData != nil || result.leftMinutes != nil ||
                        result.leftText != nil || result.isUnlimited == true else { throw APIError.invalid }
                failures = 0
                dataChanged = balance != nil && (balance?.leftData != result.leftData ||
                    balance?.leftFupData != result.leftFupData)
                cached = false
                balance = result
                updated = .now
                refreshHistory()
                refreshExtras()
                history.record(used: result.usedData, expiry: result.expiryDate, at: .now)
                history.save(for: profileID)
                await checkAlerts()
                do {
                    let current = SavedSession(profileID: profileID, email: email.isEmpty ? nil : email,
                                               token: token, balance: result, updated: updated)
                    let saved = [current] + sessions.filter { ($0.profileID ?? "legacy") != profileID }
                    try SessionStore.save(saved)
                    sessions = saved
                } catch {
                    message = "Couldn’t save your session and balance in Keychain."
                }
            } catch APIError.unauthorized where phase == .dashboard {
                busy = false
                signOut()
                if phase == .login && message == nil { message = "Session expired. Please sign in again." }
            } catch APIError.missingAppKey {
                message = "Set MY48_APP_KEY in the Xcode scheme’s Run environment and relaunch the app."
            } catch APIError.unknownClient {
                message = "48.ie rejected this app or device (1003). Check that MY48_APP_KEY is registered for this platform and version."
            } catch APIError.response(let status, let detail) {
                let number = String(status)
                if detail?.localizedCaseInsensitiveContains("Unknown Device or Application") == true {
                    message = "48.ie doesn’t recognize this app or device (HTTP \(number)). Check the app’s client registration."
                } else if let detail, !detail.isEmpty {
                    message = "48.ie (HTTP \(number)) — \(detail)"
                } else if status == 429 {
                    message = "Too many requests. Wait before trying again."
                } else {
                    message = "48.ie rejected the request (HTTP \(number))."
                }
            } catch APIError.missingSession {
                message = "48.ie didn’t return a session token. Please sign in again."
            } catch let error as URLError {
                if phase == .dashboard, balance != nil {
                    cached = true
                    message = "Showing the last saved balance. Refresh when you’re back online."
                } else {
                    message = "\(error.localizedDescription)"
                }
            } catch {
                switch phase {
                case .login: message = "Couldn’t read the sign-in response from 48.ie."
                case .verification: message = "Verification failed. Check your code or request a new one."
                case .dashboard: message = "Couldn’t update your balance. Refresh or sign in again."
                }
            }
        }
    }

    private(set) var invoice: Data?

    func payments() async throws -> [Payment] {
        let session = token
        let data = try await api.post("v1/http/GetTransactionHistory", ["SessionToken": session])
        guard token == session, !Task.isCancelled else { throw CancellationError() }
        return try api.decode(PaymentHistory.self, from: data).transactions
    }

    func invoiceData(id: String) async throws -> Data {
        let session = token
        let data = try await api.post("v1/http/DownloadInvoiceForSingleTransaction",
                                      ["SessionToken": session, "id": id])
        guard token == session, !Task.isCancelled else { throw CancellationError() }
        guard let pdf = PaymentHistory.invoiceData(data) else { throw APIError.invalid }
        return pdf
    }

    func loadInvoices(ids: [String]) async throws {
        if ids.count == 1, let id = ids.first {
            invoice = try await invoiceData(id: id)
            return
        }
        let combined = PDFDocument()
        for id in ids {
            let data = try await invoiceData(id: id)
            guard let document = PDFDocument(data: data) else { throw APIError.invalid }
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { throw APIError.invalid }
                combined.insert(page, at: combined.pageCount)
            }
        }
        guard combined.pageCount > 0, let result = combined.dataRepresentation() else { throw APIError.invalid }
        invoice = result
    }

    private func sendCode() async throws {
        code = ""
        _ = try await api.post(mfa, ["email": email])
        message = "Check your email for a verification code."
    }
}
