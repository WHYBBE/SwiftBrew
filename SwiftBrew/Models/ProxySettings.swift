import Foundation

enum ProxyType: String, CaseIterable, Codable {
    case none = "none"
    case system = "system"
    case http = "http"
    case socks5 = "socks5"

    var displayName: String {
        switch self {
        case .none: return L10n.noProxy
        case .system: return L10n.systemProxy
        case .http: return L10n.httpProxy
        case .socks5: return L10n.socks5Proxy
        }
    }
}

class ProxySettings: ObservableObject {
    @Published var proxyType: ProxyType = .none {
        didSet { save() }
    }
    @Published var httpHost: String = "" {
        didSet { save() }
    }
    @Published var httpPort: String = "" {
        didSet { save() }
    }
    @Published var socks5Host: String = "" {
        didSet { save() }
    }
    @Published var socks5Port: String = "" {
        didSet { save() }
    }

    private static let defaults = UserDefaults.standard
    private static let key = "proxy_settings"

    private enum CodingKeys: String, CodingKey {
        case proxyType, httpHost, httpPort, socks5Host, socks5Port
    }

    init() {
        if let data = Self.defaults.data(forKey: Self.key),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let raw = json["proxyType"] as? String, let t = ProxyType(rawValue: raw) {
                proxyType = t
            }
            httpHost = json["httpHost"] as? String ?? ""
            httpPort = json["httpPort"] as? String ?? ""
            socks5Host = json["socks5Host"] as? String ?? ""
            socks5Port = json["socks5Port"] as? String ?? ""
        }
    }

    private func save() {
        let dict: [String: Any] = [
            "proxyType": proxyType.rawValue,
            "httpHost": httpHost,
            "httpPort": httpPort,
            "socks5Host": socks5Host,
            "socks5Port": socks5Port,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: dict) {
            Self.defaults.set(data, forKey: Self.key)
        }
    }

    func environmentVariables() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        switch proxyType {
        case .none:
            env.removeValue(forKey: "ALL_PROXY")
            env.removeValue(forKey: "HTTP_PROXY")
            env.removeValue(forKey: "HTTPS_PROXY")
            env.removeValue(forKey: "http_proxy")
            env.removeValue(forKey: "https_proxy")
            env["NO_PROXY"] = "*"
        case .system:
            env.removeValue(forKey: "ALL_PROXY")
            env.removeValue(forKey: "NO_PROXY")
        case .http:
            let proxy = "http://\(httpHost):\(httpPort)"
            env["HTTP_PROXY"] = proxy
            env["HTTPS_PROXY"] = proxy
            env["http_proxy"] = proxy
            env["https_proxy"] = proxy
            env["ALL_PROXY"] = proxy
            env.removeValue(forKey: "NO_PROXY")
        case .socks5:
            let proxy = "socks5://\(socks5Host):\(socks5Port)"
            env["ALL_PROXY"] = proxy
            env.removeValue(forKey: "NO_PROXY")
        }
        return env
    }
}
