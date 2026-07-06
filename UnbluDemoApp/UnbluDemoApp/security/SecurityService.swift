import Foundation
import LocalAuthentication
#if canImport(UnbluAppIntegrityModule)
import UnbluAppIntegrityModule
#endif

/// Security bootstrap, run once at app start (MASVS-RESILIENCE, MASVS-PLATFORM): posture checks +
/// screen-capture protection via UnbluAppIntegrityModule (SDK >= 4.13.0), with a local fallback if unlinked.
enum SecurityService {

    /// true = refuse to start the session on a failed posture check (bank behavior); demo only warns.
    static let failClosed = false

    /// Toggleable because blocking also hides the view during QA screen sharing; a bank would hardcode true.
    static let blockScreenCapture = true

    /// Runs all posture checks. Returns human-readable warnings (empty = all good).
    static func performStartupChecks() -> [String] {
        var warnings: [String] = []

        // 1. Emulator/debugger detection (MASVS-RESILIENCE-2/4): either allows memory inspection/tampering.
        if isRunningInEmulatorOrDebugger() {
            warnings.append("Running in a simulator or with a debugger attached.")
        }

        // 2. Device security policy (MASVS-AUTH-2): no passcode = anyone can open the app and read conversations.
        let policy = checkDeviceSecurityPolicy()
        if !policy.isPasscodeEnabled {
            warnings.append("No device passcode is set.")
        }
        if !policy.isBiometricEnabled {
            warnings.append("Biometric authentication is not available/enrolled.")
        }

        for warning in warnings {
            print("[SecurityService] WARNING: \(warning)")
        }

        if failClosed && !warnings.isEmpty {
            // A bank would stop here: show a blocking screen and never create the Unblu client.
            print("[SecurityService] failClosed is enabled - a production app would refuse to start the session now.")
        }
        return warnings
    }

    /// Screenshot/recording protection + privacy overlay for app-switcher snapshots (MASVS-PLATFORM-3, MASVS-PRIVACY).
    static func applyScreenCaptureProtection() {
        #if canImport(UnbluAppIntegrityModule)
        if blockScreenCapture {
            AppIntegrityModuleApi.instance.disableMainWindowCaptureAndRecording()
        }
        AppIntegrityModuleApi.instance.enableBackgroundModeOverlay()
        #else
        // Graceful skip: UnbluAppIntegrityModule (SDK >= 4.13.0) not linked in this build (see README Step 5).
        print("[SecurityService] Screen capture protection skipped: UnbluAppIntegrityModule not linked.")
        #endif
    }

    // MARK: - Posture checks (SDK module when available, local fallback otherwise)

    private static func isRunningInEmulatorOrDebugger() -> Bool {
        #if canImport(UnbluAppIntegrityModule)
        return AppIntegrityModuleApi.instance.isRunningInEmulatorOrDebugger()
        #else
        #if targetEnvironment(simulator)
        return true
        #else
        // Standard sysctl P_TRACED check - detects an attached debugger.
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let result = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        return result == 0 && (info.kp_proc.p_flag & P_TRACED) != 0
        #endif
        #endif
    }

    private static func checkDeviceSecurityPolicy() -> (isPasscodeEnabled: Bool, isBiometricEnabled: Bool) {
        #if canImport(UnbluAppIntegrityModule)
        let policy = AppIntegrityModuleApi.instance.checkDeviceSecurityPolicy()
        return (policy.isPasscodeEnabled, policy.isBiometricEnabled)
        #else
        let context = LAContext()
        let passcode = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        let biometrics = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return (passcode, biometrics)
        #endif
    }

    /*
     * Server-backed integrity APIs, documented in README Step 4 — not wired in this visitor-only demo:
     *
     *   // App Attest / DeviceCheck:
     *   AppIntegrityModuleApi.instance.attestKey(challenge: serverChallenge) { keyId, attestation in ... }
     *   AppIntegrityModuleApi.instance.generateAssertion(keyId: keyId, challenge: data) { assertion in ... }
     *   AppIntegrityModuleApi.instance.generateDeviceToken { deviceCheckToken in ... }
     *
     *   // Device binding:
     *   let binding = AppIntegrityModuleApi.instance.getDeviceBindingApi(
     *       clientConfiguration: config, username: "...", password: "...", restPath: nil)
     *   binding.registerWithQrPayload(qrPayload: scannedQr) { result in
     *       // on success: config.customCookies = binding.sessionUnbluCookies ?? []
     *   }
     *
     *   // Orchestrated integrity flow (SDK's canonical DeviceIntegrityVerifier wiring):
     *   let api = AppIntegrityModuleApi.instance
     *   let verifier = AppIntegrityModuleApi.DeviceIntegrityVerifier(
     *       verifyDeviceToken: { token, done in api.verifyDeviceToken(unbluAgent: agent, token: token, completion: done) },
     *       getChallenge:      { done in api.getChallenge(unbluAgent: agent, completion: done) },
     *       verifyAttestation: { att, ch, keyId, done in api.verifyAttestation(unbluAgent: agent, attestationObject: att, challenge: ch, keyId: keyId, completion: done) },
     *       verifyAssertion:   { asr, ch, keyId, done in api.verifyAssertion(unbluAgent: agent, assertionObject: asr, challenge: ch, keyId: keyId, completion: done) })
     *   AppIntegrityModuleApi.handleDeviceIntegrityChecks(verifier: verifier) { isOk in ... }
     *
     *   // Low-level device-binding key primitives:
     *   //   generateKeyPair() / encodedExistingPublicKey() -> base64 SPKI public key
     *   //   signBindingChallenge(challenge:) -> signature,  resetKeyPair() -> discard key
     *
     *   // Stable per-install device identifier:
     *   //   AppIntegrityModuleApi.instance.isFirstLaunch / .getDeviceIdentifier()
     *
     *   // Forced app update:
     *   AppIntegrityModuleApi.instance.checkForAppUpdate { updateNeeded, current, latest in ... }
     *   AppIntegrityModuleApi.instance.enforceAppUpdate(appID: "123456789") { ... } // opens the App Store page
     */
}
