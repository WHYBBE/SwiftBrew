import Foundation

struct BrewServiceItem: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let status: String
    let user: String?
    let file: String?
    let running: Bool
    let loaded: Bool
    let pid: Int?
    let command: String?

    var statusDisplay: String {
        if running { return "started" }
        return status.isEmpty ? "none" : status
    }
}

struct BrewServiceJSON: Decodable {
    let name: String
    let status: String?
    let user: String?
    let file: String?
    let running: Bool?
    let loaded: Bool?
    let pid: Int?
    let command: String?

    func toItem() -> BrewServiceItem {
        BrewServiceItem(
            name: name,
            status: status ?? "none",
            user: user,
            file: file,
            running: running ?? false,
            loaded: loaded ?? false,
            pid: pid,
            command: command
        )
    }
}

struct BrewTapInfo: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let remote: String?
    let official: Bool
    let formulaCount: Int
    let caskCount: Int
    let path: String?
}

struct BrewTapJSON: Decodable {
    let name: String
    let remote: String?
    let official: Bool?
    let path: String?
    let formulaNames: [String]?
    let caskTokens: [String]?

    enum CodingKeys: String, CodingKey {
        case name, remote, official, path
        case formulaNames = "formula_names"
        case caskTokens = "cask_tokens"
    }

    func toInfo() -> BrewTapInfo {
        BrewTapInfo(
            name: name,
            remote: remote,
            official: official ?? false,
            formulaCount: formulaNames?.count ?? 0,
            caskCount: caskTokens?.count ?? 0,
            path: path
        )
    }
}
