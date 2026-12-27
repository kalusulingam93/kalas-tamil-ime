import Carbon
import Cocoa
import InputMethodKit

/// `KalasTamilTypewriter --register`: tell the system about the installed input
/// method and turn it on. Run by the installer as the logged-in user.
func register() -> Int32 {
    let status = TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
    guard status == noErr else {
        fputs("TISRegisterInputSource failed: \(status)\n", stderr)
        return 1
    }
    let filter = [kTISPropertyBundleID as String: Bundle.main.bundleIdentifier ?? ""] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue(),
          let sources = (list as NSArray) as? [TISInputSource], !sources.isEmpty else {
        fputs("Registered, but not listed yet. Sign out and in, then add it in System Settings.\n", stderr)
        return 1
    }
    for source in sources { TISEnableInputSource(source) }
    return 0
}

if CommandLine.arguments.contains("--register") {
    exit(register())
}

let connection = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String
guard let server = IMKServer(name: connection, bundleIdentifier: Bundle.main.bundleIdentifier) else {
    fputs("Could not start the input method server\n", stderr)
    exit(1)
}
withExtendedLifetime(server) {
    NSApplication.shared.run()
}
