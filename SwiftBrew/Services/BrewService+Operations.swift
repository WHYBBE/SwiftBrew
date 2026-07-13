import Foundation

extension BrewService {
    nonisolated func installStreaming(name: String, isCask: Bool, proxySettings: ProxySettings) -> OutputStream {
        var args = ["install"]
        if isCask { args.append("--cask") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "install")
    }

    nonisolated func uninstallStreaming(name: String, isCask: Bool, proxySettings: ProxySettings) -> OutputStream {
        var args = ["uninstall"]
        if isCask { args.append("--cask") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "uninstall")
    }

    nonisolated func upgradeStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["upgrade", name], proxySettings: proxySettings, taskPrefix: "upgrade")
    }

    nonisolated func updateBrewStreaming(proxySettings: ProxySettings, verbose: Bool = false) -> OutputStream {
        var args = ["update"]
        if verbose { args.append("-v") }
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "update")
    }

    nonisolated func upgradeAllStreaming(proxySettings: ProxySettings, greedy: Bool = false, verbose: Bool = false) -> OutputStream {
        var args = ["upgrade"]
        if greedy { args.append("--greedy") }
        if verbose { args.append("-v") }
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "upgrade_all")
    }

    nonisolated func upgradeSelectedStreaming(names: [String], greedy: Bool = false, verbose: Bool = false, proxySettings: ProxySettings) -> OutputStream {
        var args = ["upgrade"]
        if greedy { args.append("--greedy") }
        if verbose { args.append("-v") }
        args.append(contentsOf: names)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "upgrade_sel")
    }

    /// Doctor often exits non-zero when issues are found; still treat as success for the UI stream.
    nonisolated func doctorStreaming(proxySettings: ProxySettings, verbose: Bool = false) -> OutputStream {
        var args = ["doctor"]
        if verbose { args.append("-v") }
        return streamViaShared(
            arguments: args,
            proxySettings: proxySettings,
            taskPrefix: "doctor",
            allowNonZeroExit: true
        )
    }
}
