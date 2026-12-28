import Foundation

/// Updates are controlled by the existing VIP backend configuration.
/// The public Gitee manifest and Releases API are intentionally not queried:
/// an update is offered only when the owner enables it in the backend
/// (which is managed through the Telegram owner workflow).
enum AppUpdateChecker {
    static let dismissedVersionKey = "update.dismissedVersion"
    static let lastForegroundCheckKey = "update.lastForegroundCheck"
    static let foregroundThrottleInterval: TimeInterval = 5 * 60
    private static let appConfigURL = URL(string: "https://api.panelreseller.shop/v1/app-config")!

    struct Offer: Identifiable {
        let id = UUID()
        let version: String
        let url: URL
        var downloadURL: URL?
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static func dismiss(version: String) {
        UserDefaults.standard.set(version, forKey: dismissedVersionKey)
    }

    enum CheckOutcome {
        case upToDate
        case updateAvailable(Offer)
        case failure(FailureReason)
    }

    enum FailureReason: Error, Equatable {
        case offline
        case httpStatus(Int)
        case badResponse
        case other(String)

        var localizationKey: String {
            switch self {
            case .offline: return "update.failure.offline"
            case .httpStatus: return "update.failure.http"
            case .badResponse: return "update.failure.bad_response"
            case .other: return "update.failure.other"
            }
        }
    }

    private struct OwnerUpdateConfig: Decodable {
        let latest_version: String?
        let update_url: String?
        let update_message: String?
        let force_update_enabled: Bool?
        let update_required: Bool?
    }

    /// A manual check also respects the owner's update switch.
    static func checkWithOutcome() async -> CheckOutcome {
        do {
            guard let offer = try await ownerControlledOffer() else { return .upToDate }
            return .updateAvailable(offer)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
                 .cannotConnectToHost, .dnsLookupFailed, .timedOut,
                 .internationalRoamingOff, .dataNotAllowed:
                return .failure(.offline)
            default:
                return .failure(.other(error.localizedDescription))
            }
        } catch {
            return .failure(.other(error.localizedDescription))
        }
    }

    static func checkIgnoringDismissal() async -> Offer? {
        return try? await ownerControlledOffer()
    }

    static func throttledForegroundCheck() async -> Offer? {
        let now = Date().timeIntervalSince1970
        let last = UserDefaults.standard.double(forKey: lastForegroundCheckKey)
        guard now - last >= foregroundThrottleInterval else { return nil }
        UserDefaults.standard.set(now, forKey: lastForegroundCheckKey)
        return await check()
    }

    static func check() async -> Offer? {
        return try? await ownerControlledOffer()
    }

    /// No Gitee/GitHub fallback: an absent or disabled backend update means
    /// no update prompt. Telegram owner controls the backend's update fields.
    private static func ownerControlledOffer() async throws -> Offer? {
        var components = URLComponents(url: appConfigURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "app_version", value: currentVersion),
            URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970 / 60)))
        ]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FailureReason.badResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw FailureReason.httpStatus(http.statusCode)
        }
        guard let config = try? JSONDecoder().decode(OwnerUpdateConfig.self, from: data) else {
            throw FailureReason.badResponse
        }

        // Both owner switches must explicitly be enabled. Missing values
        // default to OFF, preventing accidental prompts for existing users.
        guard config.force_update_enabled == true,
              config.update_required == true,
              let rawVersion = config.latest_version,
              let urlString = config.update_url,
              let url = URL(string: urlString),
              ["https", "http"].contains(url.scheme?.lowercased() ?? "") else {
            return nil
        }

        let remote = normalize(rawVersion)
        guard !remote.isEmpty, isNewer(remote, than: currentVersion) else { return nil }
        return Offer(version: remote, url: url, downloadURL: url)
    }

    static func normalize(_ version: String) -> String {
        var value = version.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("v") { value.removeFirst() }
        return value
    }

    static func isNewer(_ remote: String, than local: String) -> Bool {
        let remoteParts = numericParts(normalize(remote))
        let localParts = numericParts(normalize(local))
        let count = max(remoteParts.count, localParts.count)
        for i in 0..<count {
            let r = i < remoteParts.count ? remoteParts[i] : 0
            let l = i < localParts.count ? localParts[i] : 0
            if r != l { return r > l }
        }
        return false
    }

    private static func numericParts(_ version: String) -> [Int] {
        let core = version.split(separator: "-").first.map(String.init) ?? version
        return core.split(separator: ".").compactMap { Int($0.filter(\.isNumber)) }
    }
}
