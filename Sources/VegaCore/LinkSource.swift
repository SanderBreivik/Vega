/// Shared system processes can send events on behalf of many unrelated apps.
public enum LinkSource {
    public static func isRelay(_ id: String) -> Bool {
        switch id.lowercased() {
        case "com.apple.coreservices.launchservicesd", "com.apple.lsd",
             "com.apple.coreservices.uiagent", "com.apple.coreservicesuiagent",
             "com.apple.launchservices", "com.apple.open", "com.apple.launchservices.open",
             "com.apple.webkit.webcontent", "com.apple.webkit.networking":
            return true
        default:
            return false
        }
    }
}
