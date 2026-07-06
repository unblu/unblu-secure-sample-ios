import Foundation

// SECURITY (MASVS-STORAGE-1 / MASVS-CODE-1): values come from gitignored UnbluConfig.plist,
// copied from UnbluConfig-template.plist — never commit real credentials (see README Step 8).
class Configuration {
    static let callKitIcon = "go-to-app"

    /// Values loaded from UnbluConfig.plist if present; empty strings otherwise.
    private static let plist: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "UnbluConfig", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: Any] else {
            print("[Configuration] UnbluConfig.plist not found - copy UnbluConfig-template.plist and fill in your values.")
            return [:]
        }
        return dict
    }()

    /// MDM managed app configuration (standard AppConfig key). Preferred source: values pushed by
    /// your MDM at runtime are never embedded in the app binary or its bundle.
    private static var managedConfig: [String: Any] {
        UserDefaults.standard.dictionary(forKey: "com.apple.configuration.managed") ?? [:]
    }

    /// MDM managed configuration wins over the local plist for every key.
    private static func value(_ key: String) -> String {
        (managedConfig[key] as? String) ?? (plist[key] as? String) ?? ""
    }

    static var unbluApiKey: String { value("UnbluApiKey") }
    static var unbluServerUrl: String { value("UnbluServerUrl") }
    static var unbluServerEntryPath: String {
        let path = value("UnbluServerEntryPath")
        return path.isEmpty ? "/unblu" : path
    }

    // MARK: - Security-related configuration (all optional; demo runs without them)

    /// Bundled .cer name (no extension) for certificate pinning; empty = disabled (MASVS-NETWORK-2, README Step 1).
    static var pinnedServerCertificateName: String { value("PinnedServerCertificateName") }

    /// mTLS: .p12 name (no extension) + password; empty = disabled. Do NOT embed these in the app:
    /// deliver at least the password (ideally the whole identity) via MDM managed configuration —
    /// this getter already prefers MDM. Best: MDM-provisioned Keychain identity (README Step 2).
    static var mtlsPkcs12FileName: String { value("MtlsPkcs12FileName") }
    static var mtlsPkcs12Password: String { value("MtlsPkcs12Password") }

    /// Optional short-lived JWT from YOUR backend for visitor SSO; nil = anonymous session (MASVS-AUTH-1, README Step 3).
    static var accessTokenProvider: (() -> String?)? = nil
}
