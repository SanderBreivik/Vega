import Foundation

/// Removes well-known tracking parameters (utm_*, fbclid, gclid, …) from web links.
public enum LinkCleaner {
    private static let prefixes = ["utm_", "pk_", "mtm_", "hsa_"]
    private static let exact: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "wbraid", "gbraid", "msclkid", "yclid", "twclid", "ttclid",
        "igshid", "mc_eid", "mc_cid", "_hsenc", "_hsmi", "mkt_tok", "li_fat_id", "oly_enc_id",
        "oly_anon_id", "vero_id", "ref_src", "s_cid",
    ]

    /// Returns the URL without tracking parameters. Non-web URLs and URLs without any are returned unchanged.
    public static func clean(_ url: URL) -> URL {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = parts.percentEncodedQueryItems, !items.isEmpty else { return url }
        let kept = items.filter { !isTracking($0.name) }
        guard kept.count != items.count else { return url }
        parts.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return parts.url ?? url
    }

    static func isTracking(_ name: String) -> Bool {
        let n = name.lowercased()
        return exact.contains(n) || prefixes.contains { n.hasPrefix($0) }
    }
}
