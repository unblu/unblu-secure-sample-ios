import Foundation
import UnbluCoreSDK
import UnbluMobileCoBrowsingModule
import SwiftUI

class ConversationInterceptor: UnbluConversationInterceptor {
    func conversationIsPreparing(
        withType conversationType: ConversationType,
        customVisitorData: String?,
        onComplete: @escaping (String?) -> Void
    ) {
        onComplete(customVisitorData)
    }
}

/// SECURITY (MASVS-PLATFORM-2): the SDK default opens every agent-sent link; this handler
/// opens only https links to allowlisted hosts and blocks all other schemes.
final class AllowlistedExternalLinkHandler: UnbluExternalLinkHandler {
    private let allowedHosts: Set<String>

    init(extraAllowedHosts: [String] = []) {
        var hosts = Set(extraAllowedHosts)
        if let unbluHost = URL(string: Configuration.unbluServerUrl)?.host {
            hosts.insert(unbluHost)
        }
        allowedHosts = hosts
    }

    func decidePolicy(for url: URL) -> UnbluExternalLinkHandlingPolicy {
        guard url.scheme?.lowercased() == "https",
              let host = url.host,
              allowedHosts.contains(host) else {
            print("[UnbluClient] Blocked external link: \(url)")
            return .block
        }
        return .open
    }
}

public class UnbluUiState: ObservableObject {
    @Published var isOverview: Bool = true
    @Published var unbluView: UIView?
    /// Device-posture warnings from SecurityService, shown as a banner in ContentView.
    @Published var securityWarnings: [String] = []
}

public class UnbluClient {
    var callModule: UnbluCallModuleApi?
    var unbluVisitorClient: UnbluVisitorClient?
    var userNotificationCenter = NotificationCenterDelegate()
    var unbluConfiguration: UnbluClientConfiguration?
    var visitorDelegate: VisitorClientDelegate?
    var unbluUiState = UnbluUiState()
    var callDelegate: CallModuleDelegate?
    var coDelegate: CoBrowsingDelegate?
    var coBrowsingModule: UnbluMobileCoBrowsingModuleApi?

    func createConfiguration() {
        UnbluClientConfiguration.callKitProviderIconResourceName = Configuration.callKitIcon
        unbluConfiguration = createUnbluConfig()

        // SECURITY (MASVS-PRIVACY): .Encrypted keeps message text out of the APNs payload; decrypted on-device.
        unbluConfiguration?.unbluPushNotificationVersion = .Encrypted //.EncryptedService

        // SECURITY (MASVS-PLATFORM-2): restrict the SDK WebView to the Unblu server; extend only for SSO redirects.
        unbluConfiguration?.internalUrlPatternWhitelist = makeInternalUrlWhitelist()

        // SECURITY (MASVS-NETWORK-2): certificate pinning / mTLS, if configured.
        unbluConfiguration?.authenticationChallengeDelegate = makeAuthenticationChallengeDelegate()

        // SECURITY (MASVS-AUTH-1): visitor SSO via short-lived JWT from YOUR backend instead of anonymous session.
        if let jwt = Configuration.accessTokenProvider?() {
            unbluConfiguration?.accessToken = UnbluClientConfiguration.AccessToken(token: jwt, type: .JWT)
        }

        // Register Call Module
        callModule = UnbluCallModuleProvider.create()
        try? unbluConfiguration?.register(module: callModule!)
        callDelegate = CallModuleDelegate(self)
        callModule?.delegate = callDelegate

        // Configure CoBrowsing Module
        let coBrowsingConfig = UnbluMobileCoBrowsingModuleConfiguration(
            privateViews: [],
            maxWindowCapturingLevel: .alert + 2
        )
        coBrowsingModule = UnbluMobileCoBrowsingModuleProvider.create(config: coBrowsingConfig)
        try? unbluConfiguration?.register(module: coBrowsingModule!)
        coDelegate = CoBrowsingDelegate(self)
        coBrowsingModule?.delegate = coDelegate

        // Set Notification Center Delegate
        UNUserNotificationCenter.current().delegate = userNotificationCenter
    }

    func createVisitorClient(_ cookies: [HTTPCookie]) -> Bool {
        unbluConfiguration?.customCookies = Set(
            cookies.map { UnbluCookie(name: $0.name, value: $0.value, expiryDate: $0.expiresDate) }
        )
        return createVisitorClient()
    }

    func createVisitorClient() -> Bool {
        guard let config = unbluConfiguration else { return false }

        unbluVisitorClient = Unblu.createVisitorClient(withConfiguration: config)

        // SECURITY (MASVS-STORAGE-2 / MASVS-PRIVACY): verbose logs leak session details to syslog — Debug only.
        #if DEBUG
        Unblu.logLevel = .debug
        Unblu.enableDebugOutput = true
        #else
        Unblu.logLevel = .none
        Unblu.enableDebugOutput = false
        #endif

        visitorDelegate = VisitorClientDelegate(self)
        callDelegate?.unbluClient = self
        unbluVisitorClient?.visitorDelegate = visitorDelegate

        DispatchQueue.main.async {
            self.unbluUiState.unbluView = self.unbluVisitorClient?.view
        }

        unbluVisitorClient?.conversationInterceptor = ConversationInterceptor()
        return true
    }

    private func createUnbluConfig() -> UnbluClientConfiguration {
        var configuration = UnbluClientConfiguration(
            unbluBaseUrl: Configuration.unbluServerUrl,
            apiKey: Configuration.unbluApiKey,
            // SECURITY (MASVS-STORAGE-1): Keychain-backed instead of the plaintext UserDefaults default.
            preferencesStorage: KeychainPreferencesStorage(),
            fileDownloadHandler: UnbluDefaultFileDownloadHandler(),
            // SECURITY (MASVS-PLATFORM-2): https + allowlist instead of "open everything".
            externalLinkHandler: AllowlistedExternalLinkHandler()
        )
        configuration.entryPath = Configuration.unbluServerEntryPath
        // SECURITY (MASVS-STORAGE-1): SDK secret storage (e.g. push decryption keys), needs SDK >= 4.13.0.
        configuration.securePreferencesStorage = KeychainPreferencesStorage()
        return configuration
    }

    /// Allow only the configured Unblu host over https; empty if no URL set (the SDK adds the base URL itself).
    private func makeInternalUrlWhitelist() -> [NSRegularExpression] {
        guard let host = URL(string: Configuration.unbluServerUrl)?.host else { return [] }
        let escapedHost = NSRegularExpression.escapedPattern(for: host)
        return [
            try! NSRegularExpression(pattern: "^https://\(escapedHost)(:[0-9]+)?(/.*)?$", options: [])
        ]
    }

    /// TLS challenge delegate for certificate pinning and optional mTLS (MASVS-NETWORK-2, README Steps 1-2).
    /// Returns nil when neither is configured, so the demo falls back to system trust (ATS still enforced).
    private func makeAuthenticationChallengeDelegate() -> AuthenticationChallengeDelegate? {
        var policies: [String: UnbluAuthenticationChallengePolicy] = [:]

        let certName = Configuration.pinnedServerCertificateName
        if !certName.isEmpty, let host = URL(string: Configuration.unbluServerUrl)?.host {
            do {
                let certificate = try UnbluAuthenticationChallengeCertificate(name: certName, extension: "cer")
                policies[host] = UnbluAuthenticationChallengePolicy(certificates: [certificate])
            } catch {
                // A production app must FAIL CLOSED here: a missing/invalid pin may mean a tampered bundle.
                print("[UnbluClient] WARNING: pinning certificate '\(certName).cer' could not be loaded (\(error)) - continuing WITHOUT pinning (demo only).")
            }
        }

        let p12Name = Configuration.mtlsPkcs12FileName
        if !p12Name.isEmpty {
            return UnbluAuthenticationChallengeHandler(
                policies: policies,
                pkcs12FileName: p12Name,
                pkcs12Password: Configuration.mtlsPkcs12Password
            )
        }
        if !policies.isEmpty {
            return UnbluAuthenticationChallengeHandler(policies: policies)
        }
        return nil
    }

    func startConnection(completionHandler: @escaping () -> Void) {
        guard let client = unbluVisitorClient else {
            completionHandler()
            return
        }

        client.isInitialized { isInitialized in
            if !isInitialized {
                client.start { result in
                    completionHandler()
                }
            }
        }
    }

    /// Secure logout (MASVS-AUTH-3): the SDK has no logout() — stop the client and drop the configuration
    /// (accessToken, cookies) so restart needs fresh auth; also invalidate the session server-side.
    func stop(completionHandler: @escaping () -> Void) {
        guard let client = unbluVisitorClient else {
            completionHandler()
            return
        }

        client.stop { _ in
            self.callModule = nil
            self.unbluVisitorClient = nil
            self.unbluConfiguration = nil
            self.visitorDelegate = nil
            self.coDelegate = nil
            self.coBrowsingModule = nil
            completionHandler()
        }
    }
}
