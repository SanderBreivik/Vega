import Foundation
import Darwin

public enum WebLink {
    public static func isValid(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return false }

        if host.contains(":") {
            guard let literal = URLComponents(url: url, resolvingAgainstBaseURL: false)?.host,
                  literal.hasPrefix("["), literal.hasSuffix("]") else { return false }
            var address = in6_addr()
            return inet_pton(AF_INET6, String(literal.dropFirst().dropLast()), &address) == 1
        }

        // Foundation supplies ASCII (Punycode) for internationalized domain names.
        let name = host.hasSuffix(".") ? host.dropLast() : host[...]
        guard !name.isEmpty, name.utf8.count <= 253 else { return false }
        return name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
            (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-" &&
                label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }
}
