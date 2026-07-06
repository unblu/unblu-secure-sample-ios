
# Unblu SDK Demo Application

This application serves as a demonstration of the Unblu SDK's capabilities, showcasing the simplest method of integrating and utilizing the SDK — **hardened to serve as a reference for a secure integration** aligned with the [OWASP Mobile Application Security Verification Standard (MASVS)](https://mas.owasp.org/MASVS/).

It provides a foundation for reproducing potential issues or bugs and offers a framework for debugging and testing purposes.

Feel free to submit issues, feature requests, or pull requests to enhance the functionality of this demo application.


## General Unblu iOS Integration Guide

This guide will help you integrate Unblu into your iOS application.

The steps described below are implemented in this project. However, it is crucial to be aware of the most important step, which you must perform in every project that uses our SDK.

If any aspects are found to be missing, please review the project and code to check how it is configured.

## 1. Prerequisites

- **Apple Developer Account** (for provisioning and signing iOS apps).
- **Xcode** (latest stable version is recommended).
- **Swift Package Manager (SPM)** for dependency management (no CocoaPods required).
- **Unblu SDK Credentials** (e.g., API key, domain, environment details) provided by Unblu.
- **iOS 14 or later** (recommended minimum target).


## 2. Installation

All dependencies are consumed via Swift Package Manager — this project does not use CocoaPods.

### LiveKit WebRTC XCFramework (SPM)

Starting with version 4.9.5, add a SwiftPM dependency to LiveKit’s webrtc-xcframework.

To do this in Xcode:

- Open your project/workspace in Xcode.
- Go to File "Add Packages…"
- In the Search or Enter Package URL field, enter:

```

https://github.com/livekit/webrtc-xcframework.git
```

- Choose the dependency version/rules (e.g., Up to Next Major, Exact, etc.) and then click Add Package.
- Make sure to select your target to link the LiveKit WebRTC XCFramework.

### Adding Unblu iOS SDK XCFrameworks

-	Open your Xcode project (or workspace).
-	Go to File » Add Packages… (again).
-	In the Search or Enter Package URL field, enter:

```
https://github.com/unblu/ios-sdk-xcframeworks
```


## 3. Project Configuration


### 3.1 Capabilities

1.	Push Notifications (Optional)
•	If you plan to receive in-app notifications for chats or calls, enable Push Notifications in Signing & Capabilities.
•	Add Background Modes if you want to handle these notifications while your app is in the background.
2.	Background Modes (Optional)
•	Enable Voice over IP or Audio, AirPlay, and Picture in Picture if you plan to support ongoing call sessions when the app enters the background.
3.	Keychain Access Groups (Optional)
•	If you’re using the service notification extension (see the documentation), you must add Keychain Access Groups and enable Keychain Sharing.

### 3.2 Info.plist Permissions & Keys

Since Unblu can utilize camera and microphone for video and audio calls, add the following usage descriptions to your Info.plist:

```
<key>NSCameraUsageDescription</key>
<string>The camera is used for video calls with an advisor.</string>

<key>NSMicrophoneUsageDescription</key>
<string>The microphone is used for audio and video calls with an advisor.</string>
```

### 3.3 App Transport Security (ATS)

**Keep ATS strict — do not add any `NSAppTransportSecurity` exceptions.**

With no `NSAppTransportSecurity` entry in your Info.plist, iOS enforces HTTPS with TLS 1.2+, forward secrecy, and valid certificates for every connection the app and the embedded Unblu WebView make. Your Unblu Collaboration Server must be reachable via proper HTTPS — which it must be in any production deployment anyway.

An earlier version of this guide suggested `NSAllowsArbitraryLoads=true` for servers with non-HTTPS endpoints. **Never do this**: it silently disables transport security for the entire app and will get flagged in every security review and App Store review. If a test server only speaks plain HTTP, fix the server (or use a narrowly-scoped, Debug-only exception domain — never `NSAllowsArbitraryLoads`).

### 3.4 Add credentials to the (non-committed) config file

The demo reads its credentials from an `UnbluConfig.plist` that is **not part of the repository** (see [Secrets handling](#step-8-secrets-handling--nothing-sensitive-in-the-repo)):

1. Copy `UnbluDemoApp/UnbluDemoApp/unblu/UnbluConfig-template.plist` to `UnbluConfig.plist` in the same folder.
2. Fill in `UnbluServerUrl` and `UnbluApiKey`.
3. `UnbluConfig.plist` is gitignored — keep it that way.


## 4. Key Implementation Steps with Code


### 4.1	Create client configuration.
Here you configure specific client settings, including push notifications, whitelists and other related options.

```
let config = UnbluConfiguration()

```

### 4.2	Create the modules that will be used.
Here you can configure specific module settings and assign a delegate class to handle events related to the module.

```

let callModule = UnbluCallModuleProvider.create()
let coBrowsingConfig = MobileCoBrowsingConfiguration()
let coBrowsingModule = UnbluMobileCoBrowsingModuleProvider.create(config: coBrowsingConfig)

```

### 4.3	Register Modules.

```
config.register(module: callModule!)
config.register(module: coBrowsingModule!)
```

### 4.4	Create Client.

```
let unbluClient = Unblu.createVisitorClient(withConfiguration: config)
```

### 4.5	Start Client and wait for completion.
When the client starts, it attempts to load the initial JavaScript scripts and establish a connection via the JavaScript API to the collaboration server.
```
unbluClient.start { result in
    print(result.isSuccess ? "Client started" : "Failed to start")
}
```

### 4.6 Embed Unblu View into the UI
Usually, it is better to add the view after the client has started. The view is an Unblu container that extends UIView and contains an embedded WKWebView.
```
if let unbluView = unbluClient.view {
    someParentView.addSubview(unbluView)
}
```


## 5. Building an .ipa

Use [`scripts/build-ipa.sh`](scripts/build-ipa.sh). Every iOS install must be code-signed by Apple's rules, so pick the variant that matches what you have:

| Command | Requires | Installs on |
|---|---|---|
| `./scripts/build-ipa.sh --method development --team <TEAM_ID>` | Apple Developer account | Devices registered in your developer profile |
| `./scripts/build-ipa.sh --method ad-hoc --team <TEAM_ID>` | Apple Developer account | Devices whose UDIDs are in the ad-hoc profile |
| `./scripts/build-ipa.sh --method enterprise --team <TEAM_ID>` | Apple Developer **Enterprise** Program | Any device (in-house distribution only) |
| `./scripts/build-ipa.sh --method app-store --team <TEAM_ID>` | Apple Developer account | Via TestFlight / App Store only |
| `./scripts/build-ipa.sh --unsigned` | Nothing | Not directly — re-sign with AltStore, Sideloadly, Apple Configurator, or your MDM |

Output lands in `dist/`. There is deliberately no way to build an IPA that installs on arbitrary devices without signing — that restriction is Apple's, not the script's. The `--unsigned` variant plus a re-signing sideload tool is the closest equivalent for testing; note that free Apple IDs cannot sign the push-notification entitlement or the notification service extension, so push may be dropped by such tools while chat keeps working.

Signed methods use automatic signing (`-allowProvisioningUpdates`), so Xcode must be logged in to your Apple ID (Xcode ▸ Settings ▸ Accounts).

### 5.1 Building for penetration testing

Unlike Android, iOS has **no APK-equivalent that installs on any device unsigned** — Apple enforces signing at install time. The practical options for a pen test, easiest first:

1. **A specific test device you control (simplest).** Register the device's UDID and install a signed build straight onto it. A free Apple ID works:
   ```bash
   ./scripts/build-ipa.sh --method development --team <TEAM_ID>
   ```
   Or just open the workspace in Xcode, plug in the device, and press Run. This is the usual pen-test setup: one or two dedicated test phones.

2. **Any device via a re-signing sideload tool.** Build unsigned, then let the tool re-sign with the target device's own certificate:
   ```bash
   ./scripts/build-ipa.sh --unsigned      # -> dist/UnbluDemoApp-unsigned.ipa
   ```
   Load that `.ipa` into **Sideloadly**, **AltStore**, or **Apple Configurator** on each test device. Caveat: free Apple IDs can't sign the push entitlement or the app extension, so those tools may drop the `NotificationServiceDecoder` (push stops working; chat is unaffected).

3. **A fleet of devices with no per-device registration.** Only the **Apple Developer Enterprise Program** allows this:
   ```bash
   ./scripts/build-ipa.sh --method enterprise --team <TEAM_ID>
   ```

**Intercepting traffic:** the app keeps ATS strict and (once you enable it) pins the server certificate, so a proxy like Burp/mitmproxy won't see traffic by default even with its CA trusted. For an authorized test, temporarily install the proxy CA on the device **and** disable pinning in the build — leave `PinnedServerCertificateName` empty in `UnbluConfig.plist` (it's off by default). Re-enable both before testing the shipped configuration.

---

# Securing your Unblu integration (OWASP MASVS)

This section walks through the security measures implemented in this demo (and a few that are documented but require your backend), each mapped to the [OWASP MASVS](https://mas.owasp.org/MASVS/) control group it addresses. The code references point to the actual files in this project, so you can copy the pattern directly.

> **Honesty note:** items marked *(implemented)* are wired up in this demo. Items marked *(documented)* require a server component or a newer SDK and are shown as commented examples — do not assume they are active just because they appear in the code.

**Versions:** this demo pins `ios-sdk-xcframeworks` **4.13.5**. The `UnbluAppIntegrityModule` (Step 4/5) ships as a separate SPM product starting with 4.13.0 and **is linked into the app target**, so the SDK-based integrity checks and screen-capture protection are active. The demo code remains `#if canImport`-gated with a small local fallback, so it still compiles if you remove the module or pin an older SDK.

## Step 1: Strict ATS + certificate pinning — `MASVS-NETWORK`

### 1a. Keep ATS strict *(implemented)*

**What:** `Info.plist` contains **no** `NSAppTransportSecurity` key (see the comment in the file). iOS then enforces HTTPS, TLS 1.2+, and valid certificates for all connections, including everything inside the Unblu WebView.

**Why:** `NSAllowsArbitraryLoads=true` lets any component of your app talk plain HTTP, exposing session cookies and conversation content to trivial network interception (MASVS-NETWORK-1).

### 1b. Certificate pinning via `UnbluAuthenticationChallengeHandler` *(implemented, needs your certificate)*

**What:** `UnbluClient.makeAuthenticationChallengeDelegate()` builds the SDK's ready-made pinning handler when a certificate is configured:

```swift
let certificate = try UnbluAuthenticationChallengeCertificate(name: "unblu-server", extension: "cer")
config.authenticationChallengeDelegate = UnbluAuthenticationChallengeHandler(
    policies: ["your-unblu-server.example.com": UnbluAuthenticationChallengePolicy(certificates: [certificate])]
)
```

To activate it in the demo: export your server certificate, drop it into the app folder (it is picked up as a bundle resource automatically), and set `PinnedServerCertificateName` in `UnbluConfig.plist`.

Export the certificate with openssl:

```bash
# DER-encoded certificate (.cer) of the leaf:
openssl s_client -connect your-unblu-server.example.com:443 </dev/null 2>/dev/null \
  | openssl x509 -outform DER -out unblu-server.cer
```

Alternatively pin the **public key (SPKI)** instead of the certificate — survives certificate renewal as long as the key pair is reused:

```bash
# Base64 SPKI hash for public-key pinning:
openssl s_client -connect your-unblu-server.example.com:443 </dev/null 2>/dev/null \
  | openssl x509 -pubkey -noout \
  | openssl pkey -pubin -outform DER \
  | openssl dgst -sha256 -binary | base64
```

```swift
let pin = try UnbluAuthenticationChallengeCertificate(type: .der, publicKey: "<base64 SPKI>")
```

**Why:** ATS only verifies that *some* CA-trusted chain is presented. Pinning ensures the app talks to *your* server key specifically, defeating machine-in-the-middle attacks with rogue or coerced CA certificates and user-installed trust profiles (MASVS-NETWORK-2).

**Operational advice:**
- **Backup pin:** always ship at least two pins (current + backup key or the issuing CA cert). `UnbluAuthenticationChallengePolicy(certificates:)` accepts multiple certificates. A single pin plus an unplanned certificate rotation = your app locks out every user until an App Store update ships.
- **Rotation:** plan pin rotation with your certificate lifecycle — ship the new pin in an app release *before* the server switches certificates.
- **Fail closed:** the demo logs a warning and continues when the configured pin cannot be loaded, so it stays runnable against any test server. A banking app must refuse the connection instead — see the comment in `makeAuthenticationChallengeDelegate()`.

## Step 2: Mutual TLS (mTLS) — `MASVS-NETWORK`

*(implemented as an optional demo path; production pattern documented)*

**What:** the same handler supports a client identity from a bundled PKCS#12 file:

```swift
UnbluAuthenticationChallengeHandler(policies: pinningPolicies,
                                    pkcs12FileName: "client",   // client.p12 in the bundle
                                    pkcs12Password: "...")
```

In the demo, set `MtlsPkcs12FileName`/`MtlsPkcs12Password` in `UnbluConfig.plist` and add the `.p12` to the app folder. For app-side REST calls to the same server, the SDK also offers `URLSession.unbluUrlSession(file:password:)`.

**Why:** mTLS makes the server reject any client that cannot present the client certificate — stolen session cookies or API keys alone are no longer sufficient to talk to your Unblu server (MASVS-NETWORK-1).

**Production note — never embed the identity in the app:** a `.p12` + password inside the app bundle is a **demo/test pattern only** — anyone with the IPA can extract both. In order of preference:

1. **MDM-provisioned Keychain identity (best):** the MDM enrolls the device and installs the client certificate directly into the Keychain (SCEP/ACME payload); the app never handles a p12 or a password at all. Implement your own `AuthenticationChallengeDelegate` that answers the `NSURLAuthenticationMethodClientCertificate` challenge with the Keychain identity.
2. **MDM managed app configuration:** deliver the p12 password — and, if you must ship a file-based identity, its name/location — dynamically through the standard `com.apple.configuration.managed` AppConfig dictionary instead of hardcoding it. `Configuration.swift` in this demo already reads **every** config value (including `MtlsPkcs12Password`) from managed configuration first and only falls back to the local plist, so an MDM-pushed password is picked up with no code change and nothing sensitive is baked into the binary. The password can also be rotated by pushing a new managed config, without shipping an app update.
3. **Bundled p12 + hardcoded password:** acceptable only for local testing against a test server.

At minimum, the **password must not be embedded** — even if the p12 file ships with the app, a managed-config-delivered password keeps the identity unusable to anyone who only has the IPA.

## Step 3: Strong authentication & secure logout — `MASVS-AUTH`

### 3a. Visitor SSO with a JWT access token *(implemented as a hook)*

**What:** `Configuration.accessTokenProvider` is a hook that, when set, feeds a JWT into the client configuration (`UnbluClient.createConfiguration()`):

```swift
config.accessToken = UnbluClientConfiguration.AccessToken(token: jwt, type: .JWT)
```

The JWT must be minted by **your backend** (which has authenticated the user by its own means) using the private key configured in Unblu's trusted-authentication setup. Never mint JWTs on the device — the signing key would have to ship in the app.

**Why:** without an access token, visitors are anonymous; conversation history and identity guarantees are weak. Trusted authentication binds the Unblu session to your already-authenticated banking user (MASVS-AUTH-1).

### 3b. OAuth 2.0 bearer token *(documented)*

If your Unblu deployment sits behind an OAuth2/OIDC gateway, pass the bearer token via the configuration property — note the SDK property name is literally spelled `ouathToken`:

```swift
config.ouathToken = "<bearer token from your IdP>"          // (sic)
client.setOAuthToken(token: refreshedToken)                  // rotate at runtime
```

### 3c. Two-factor authentication helpers *(documented)*

The SDK ships `UnbluAuthHelper` static helpers, including `createAuthTokenAndLoginWith2FA(...)`, and `Unblu.createTwoFactorAuthWebView(...)` for rendering the 2FA step. These target agent/advisor scenarios and gateway setups; see the Unblu docs for your deployment topology.

### 3d. Secure logout *(implemented)*

**What:** the SDK has no `logout()`. Session termination in this demo is `UnbluClient.stop(...)`: it stops the client and drops the whole configuration — including `accessToken` and `customCookies` — so the next start requires fresh authentication (see the doc comment on `stop`).

**Why:** leaving tokens/cookies in memory or storage after "logout" lets a session be resumed without re-authentication (MASVS-AUTH-3). If your backend issued the JWT or session cookies, also invalidate them server-side.

## Step 4: App & device integrity — `MASVS-RESILIENCE`

These use the `UnbluAppIntegrityModule` (SPM product **`UnbluAppIntegrityModule`**, `import UnbluAppIntegrityModule`, singleton `AppIntegrityModuleApi.instance`), available from **ios-sdk-xcframeworks 4.13.0**. This demo pins 4.13.5 and links the product into the app target, so the module calls in `security/SecurityService.swift` are **active**. They remain behind `#if canImport(UnbluAppIntegrityModule)` with a minimal local fallback (sysctl `P_TRACED` debugger check, `LAContext` passcode/biometry check) so the file also compiles without the module.

### 4a. Emulator/debugger detection & device policy *(implemented)*

**What:** at app start, `SecurityService.performStartupChecks()` runs:

```swift
AppIntegrityModuleApi.instance.isRunningInEmulatorOrDebugger()   // Bool
AppIntegrityModuleApi.instance.checkDeviceSecurityPolicy()       // passcode / biometry / biometry type
```

Warnings are shown as a banner in `ContentView` and logged. The `SecurityService.failClosed` constant shows where a banking app would **block the session** instead of warning (the demo fails open so it stays usable in the simulator).

**Why:** a debugger or emulator means app memory — including conversation content and tokens — can be read and modified (MASVS-RESILIENCE-2/4). A device without a passcode has no data-protection baseline: anyone holding it can open the app (MASVS-AUTH-2 context).

**Reality check on jailbreak detection:** all client-side detection (jailbreak, debugger, emulator) is best-effort and bypassable by a determined attacker with device control. Treat it as a risk signal to combine with **server-verified** attestation (4b), not as a security boundary.

### 4b. App Attest / DeviceCheck *(documented — needs your server)*

**What:** the module wraps Apple's App Attest and DeviceCheck:

```swift
AppIntegrityModuleApi.instance.attestKey(challenge:completion:)          // one-time key attestation
AppIntegrityModuleApi.instance.generateAssertion(keyId:challenge:completion:) // per-request assertion
AppIntegrityModuleApi.instance.generateDeviceToken(completion:)          // DeviceCheck token
```

plus server-verification wrappers (`verifyDeviceToken`, `getChallenge`, `verifyAttestation`, `verifyAssertion`) and an orchestration entry point `handleDeviceIntegrityChecks(verifier:completion:)`. You wire the four wrappers into a `DeviceIntegrityVerifier` struct (or assign it once to the static `AppIntegrityModuleApi.integrityVerifier`) and the orchestrator runs the whole token → challenge → attest → verify sequence in one call:

```swift
let api = AppIntegrityModuleApi.instance
let verifier = AppIntegrityModuleApi.DeviceIntegrityVerifier(
    verifyDeviceToken: { token, done in api.verifyDeviceToken(unbluAgent: agent, token: token, completion: done) },
    getChallenge:      { done in api.getChallenge(unbluAgent: agent, completion: done) },
    verifyAttestation: { att, ch, keyId, done in api.verifyAttestation(unbluAgent: agent, attestationObject: att, challenge: ch, keyId: keyId, completion: done) },
    verifyAssertion:   { asr, ch, keyId, done in api.verifyAssertion(unbluAgent: agent, assertionObject: asr, challenge: ch, keyId: keyId, completion: done) })
AppIntegrityModuleApi.handleDeviceIntegrityChecks(verifier: verifier) { isOk in /* gate the session */ }
```

The flow: a challenge is issued server-side → the device produces an attestation/assertion signed by the Secure Enclave → the server verifies it with Apple before serving the session. **You don't need to build the verification backend yourself:** the module's `getChallenge` / `verifyAttestation` / `verifyAssertion` / `verifyDeviceToken` wrappers submit everything to the **Unblu Collaboration Server**, which performs the server-side verification — the same built-in enforcement the Android integrity module offers for Play Integrity. The flow runs against an `UnbluAgentClient` and an integrity-enabled Unblu server, which is why this **visitor-only demo documents it** (commented example at the bottom of `SecurityService.swift`) rather than wiring it.

**Why:** this is the only *non-bypassable* variant of integrity checking — the verdict is produced by Apple hardware and verified by your server, so a repackaged or instrumented app cannot fake it (MASVS-RESILIENCE-1/2).

### 4c. Device binding *(documented — needs server-side setup)*

**What:** bind an Unblu session to one physical device:

```swift
let binding = AppIntegrityModuleApi.instance.getDeviceBindingApi(
    clientConfiguration: config, username: "...", password: "...", restPath: nil)
binding.registerWithQrPayload(qrPayload: scannedQr) { result in ... }   // or registerWithToken(token:)
binding.verify(bindingId: ...) { ... }
binding.revoke(bindingId: ...) { ... }
// after registration/verification:
config.customCookies = binding.sessionUnbluCookies ?? []
// binding.localBindingId gives you the locally stored binding id
```

For custom enrollment flows against your own backend, the underlying key primitives are also public: `generateKeyPair()` / `encodedExistingPublicKey()` (base64 SPKI public key), `signBindingChallenge(challenge:)`, and `resetKeyPair()` to discard the binding key.

**Why:** a stolen credential can then only be used from the enrolled device — the binding key never leaves its Keychain/Secure Enclave (MASVS-RESILIENCE, MASVS-AUTH).

### 4d. Forced app update *(documented)*

```swift
AppIntegrityModuleApi.instance.checkForAppUpdate { updateNeeded, current, latest in ... }
AppIntegrityModuleApi.instance.enforceAppUpdate(appID: "123456789") { ... }  // sends the user to the App Store
```

**Why:** old app versions keep known vulnerabilities alive in the field; banks routinely enforce a minimum version (MASVS-CODE-2).

### 4e. Device identifier *(documented)*

The module also exposes `isFirstLaunch` and `getDeviceIdentifier()` — a stable per-install identifier useful as a fraud/risk signal (e.g. correlating sessions from the same device on your backend). Treat it as personal data under MASVS-PRIVACY: collect it only with a purpose, and don't use it as an authentication factor on its own.

## Step 5: Screen capture protection, background overlay & encrypted push — `MASVS-PLATFORM` / `MASVS-PRIVACY`

### 5a. Screenshot/recording protection + privacy overlay *(implemented)*

**What:** `SecurityService.applyScreenCaptureProtection()` calls:

```swift
AppIntegrityModuleApi.instance.disableMainWindowCaptureAndRecording()
AppIntegrityModuleApi.instance.enableBackgroundModeOverlay()   // disableBackgroundModeOverlay() to revert
```

The demo has a `blockScreenCapture` toggle because capture-blocking also breaks QA screen recordings; a bank enables it unconditionally.

**Why:** the overlay prevents chat content from being frozen into the iOS app-switcher snapshot (written to disk as an image); capture protection stops screen recording/mirroring malware and shoulder-surfing via AirPlay from exfiltrating conversation content (MASVS-PLATFORM-3, MASVS-PRIVACY).

### 5b. Encrypted push notifications *(implemented)*

**What:** `config.unbluPushNotificationVersion = .Encrypted` (in `UnbluClient.createConfiguration()`), paired with the `NotificationServiceDecoder` extension that decrypts on-device.

**Why:** with `.NotEncrypted`, message content travels in cleartext through Apple's push infrastructure and lands in the notification database. `.Encrypted` keeps the payload opaque until it is decrypted inside your app's extension (MASVS-PRIVACY, MASVS-NETWORK-1).

## Step 6: Secure local storage — `MASVS-STORAGE`

**What:** the demo replaces the SDK default `UserDefaultsPreferencesStorage` (a plaintext plist) with `KeychainPreferencesStorage` (`unblu/KeychainPreferencesStorage.swift`), a ~50-line `kSecClassGenericPassword` wrapper implementing the SDK's `UnbluPreferencesStorage` protocol (`put(key:value:)` / `get(key:)`), stored with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.

From ios-sdk-xcframeworks **4.13.0** the configuration additionally exposes `securePreferencesStorage` for secrets such as push decryption keys — the demo assigns the same Keychain storage there (see `UnbluClient.createUnbluConfig()`; on older versions the SDK falls back to a Keychain store on its own). The SDK's own `UnbluKeychainPreferencesStorage` is deprecated; the SDK explicitly asks apps to supply their own Keychain implementation, which is what this demo does.

**Why:** UserDefaults plists are unencrypted, land in backups, and are trivially readable on jailbroken devices. Keychain items are encrypted with hardware-backed keys, and `ThisDeviceOnly` keeps them out of device-to-device migrations (MASVS-STORAGE-1). Related hygiene: keep Unblu file downloads and any conversation artifacts out of **shared containers** (App Groups) unless a specific extension needs them — everything in a shared container is readable by every member app/extension.

Also note the logging discipline in `UnbluClient.createVisitorClient()`: verbose SDK logging is `#if DEBUG`-gated (`logLevel = .none`, `enableDebugOutput = false` in Release), because logs are storage too — the syslog is world-readable with physical access (MASVS-STORAGE-2).

### Data Protection entitlement *(implemented)*

**What:** `UnbluDemoApp.entitlements` sets the default data-protection class for every file the app creates:

```xml
<key>com.apple.developer.default-data-protection</key>
<string>NSFileProtectionComplete</string>
```

For signed builds, also enable the **Data Protection** capability on the App ID (Xcode ▸ Signing & Capabilities, or the developer portal) so the provisioning profile carries the entitlement.

**Why:** with `NSFileProtectionComplete`, file contents (caches, temporary downloads, databases) are encrypted with a key derived from the user's passcode and become inaccessible whenever the device is locked — so a lost or seized locked phone yields no plaintext app data, and lock-state file access bugs surface in testing instead of production (MASVS-STORAGE-1). Files that must be readable in the background (e.g. during a background fetch) can individually opt down to `.completeUntilFirstUserAuthentication`; keep the strict default for everything else. This complements the Keychain storage above — Keychain items have their own protection classes and are not affected by the file-level default.

## Step 7: Code hardening for iOS Release builds — `MASVS-RESILIENCE` / `MASVS-CODE`

None of these are demo code — they are build settings and facts to apply to your project:

- **Release optimizations:** build with `-O` (Swift Optimization Level) and whole-module optimization — the default Xcode Release configuration in this project already does this (`SWIFT_COMPILATION_MODE = wholemodule`).
- **Strip symbols:** for App Store archives, ensure `DEPLOYMENT_POSTPROCESSING = YES` and `STRIP_INSTALLED_PRODUCT = YES` so nm-visible symbols are removed from the binary; keep your dSYMs for crash symbolication (`DEBUG_INFORMATION_FORMAT = dwarf-with-dsym`, already set here).
- **No debug entitlements:** distribution profiles must not carry `get-task-allow` (App Store signing strips it automatically; verify for ad-hoc/enterprise builds with `codesign -d --entitlements - YourApp.app`). With `get-task-allow` present, any local process can attach a debugger to your shipped app.
- **Assertions off:** `ENABLE_NS_ASSERTIONS = NO` in Release (already set).
- **Obfuscation reality:** Swift has **no built-in obfuscation**; class/method names of Objective-C-visible code remain readable. Commercial obfuscators/RASP products (e.g. iXGuard, Zimperium, Promon) exist if your threat model requires them — weigh the debugging/maintenance cost. Obfuscation is a delay tactic, not a boundary (MASVS-RESILIENCE-3).

## Step 8: Secrets handling — nothing sensitive in the repo — `MASVS-STORAGE` / `MASVS-CODE`

**What:** `Configuration.swift` no longer contains hardcoded values. It reads from `UnbluConfig.plist`, which is created locally from `UnbluConfig-template.plist` and **gitignored** (see `.gitignore`). The same pattern covers the pinning certificate name and the (demo-only) mTLS values.

**Why:** credentials committed to source control leak through repo access, forks, and CI logs, and live forever in git history (MASVS-CODE-1). Note that anything shipped in the app bundle — API keys included — is extractable from the IPA; the plist pattern protects your *repository*, not the binary. Genuinely secret material (signing keys, OAuth client secrets) must stay on your backend.

An equally standard alternative is **.xcconfig files** per environment feeding Info.plist keys via build settings (`$(UNBLU_SERVER_URL)`); use whichever your CI prefers — the rule is the same: the file with real values never gets committed.

## Step 9: What the SDK does for you vs. what you must do

| Concern | Unblu SDK provides | You must do |
|---|---|---|
| Transport security | Uses system TLS/ATS | Keep ATS strict; no exceptions |
| Certificate pinning | `UnbluAuthenticationChallengeHandler` + policies | Bundle/rotate pins, choose hosts, fail closed |
| mTLS | PKCS#12 handler, `unbluUrlSession` factory | Provision identity (Keychain/MDM in production) |
| Authentication | `accessToken` (JWT), `ouathToken`, 2FA helpers | Backend that authenticates users and mints tokens |
| Session teardown | `client.stop(...)` | Clear config/tokens/cookies; invalidate server-side |
| WebView scope | Base URL auto-allowed, `internalUrlPatternWhitelist` | Keep the allowlist minimal (no `^.*$`) |
| External links | `UnbluExternalLinkHandler` hook | Implement https+allowlist policy (demo does) |
| Push privacy | `.Encrypted` push + decryption extension | Enable it; ship the service extension |
| Preferences storage | `UnbluPreferencesStorage` protocol (+ `securePreferencesStorage` ≥ 4.13) | Provide the Keychain implementation (demo does, for both) |
| Integrity | App Attest/DeviceCheck/device-binding APIs, posture checks (module ≥ 4.13.0) | Server-side verification; decide fail-open/closed |
| Screen capture | `disableMainWindowCaptureAndRecording`, background overlay (module ≥ 4.13.0) | Call them; decide UX trade-offs |
| Logging | `logLevel`, `enableDebugOutput` | Gate with `#if DEBUG`, `.none` in Release (demo does) |
| Code hardening | — | Strip symbols, no debug entitlements, optional obfuscation |

## Step 10: Release checklist

Before shipping a build that embeds the Unblu SDK:

- [ ] No `NSAppTransportSecurity` exceptions in Info.plist
- [ ] Certificate/public-key pinning configured with a **backup pin**, fail-closed on pin failure
- [ ] mTLS identity provisioned via Keychain/MDM (no `.p12` in the bundle)
- [ ] Visitor authentication via backend-minted JWT (`accessToken`); logout also invalidates server-side
- [ ] `internalUrlPatternWhitelist` contains only required hosts (never `^.*$`)
- [ ] External link handler restricts to https + allowlisted hosts
- [ ] `unbluPushNotificationVersion = .Encrypted` and the notification service extension is shipped
- [ ] Keychain-backed `preferencesStorage` and `securePreferencesStorage` (both wired in this demo)
- [ ] SDK `logLevel = .none`, `enableDebugOutput = false` in Release
- [ ] Posture checks (debugger/emulator, passcode) wired, fail-closed decision made
- [ ] Server-verified App Attest in place if your threat model requires tamper-proofing
- [ ] Screen capture protection + background privacy overlay enabled
- [ ] `DEPLOYMENT_POSTPROCESSING`/`STRIP_INSTALLED_PRODUCT` on; no `get-task-allow` in the shipped entitlements
- [ ] No credentials in the repository (`UnbluConfig.plist` gitignored); honest permission usage strings
