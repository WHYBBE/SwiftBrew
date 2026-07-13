import Foundation

extension BrewService {
    nonisolated func installStreaming(name: String, isCask: Bool, proxySettings: ProxySettings) -> OutputStream {
        var args = ["install"]
        if isCask { args.append("--cask") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "install")
    }

    nonisolated func uninstallStreaming(name: String, isCask: Bool, zap: Bool = false, proxySettings: ProxySettings) -> OutputStream {
        var args = ["uninstall"]
        if isCask { args.append("--cask") }
        if zap { args.append("--zap") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "uninstall")
    }

    nonisolated func upgradeStreaming(name: String, greedy: Bool = false, proxySettings: ProxySettings) -> OutputStream {
        var args = ["upgrade"]
        if greedy { args.append("--greedy") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "upgrade")
    }

    nonisolated func linkStreaming(name: String, force: Bool = false, proxySettings: ProxySettings) -> OutputStream {
        var args = ["link"]
        if force { args.append("--force") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "link")
    }

    nonisolated func unlinkStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["unlink", name], proxySettings: proxySettings, taskPrefix: "unlink")
    }

    nonisolated func bundleDumpStreaming(file: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(
            arguments: ["bundle", "dump", "--force", "--file=\(file)"],
            proxySettings: proxySettings,
            taskPrefix: "bundle_dump"
        )
    }

    nonisolated func bundleInstallStreaming(file: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(
            arguments: ["bundle", "install", "--file=\(file)"],
            proxySettings: proxySettings,
            taskPrefix: "bundle_install"
        )
    }

    nonisolated func reinstallStreaming(name: String, isCask: Bool, proxySettings: ProxySettings) -> OutputStream {
        var args = ["reinstall"]
        if isCask { args.append("--cask") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "reinstall")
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

    nonisolated func cleanupStreaming(proxySettings: ProxySettings, dryRun: Bool = false, verbose: Bool = false) -> OutputStream {
        var args = ["cleanup"]
        if dryRun { args.append("-n") }
        if verbose { args.append("-v") }
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "cleanup")
    }

    nonisolated func pinStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["pin", name], proxySettings: proxySettings, taskPrefix: "pin")
    }

    nonisolated func unpinStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["unpin", name], proxySettings: proxySettings, taskPrefix: "unpin")
    }

    nonisolated func leavesStreaming(proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["leaves"], proxySettings: proxySettings, taskPrefix: "leaves")
    }

    nonisolated func autoremoveStreaming(proxySettings: ProxySettings, dryRun: Bool = false) -> OutputStream {
        var args = ["autoremove"]
        if dryRun { args.append("-n") }
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "autoremove")
    }

    nonisolated func missingStreaming(proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["missing"], proxySettings: proxySettings, taskPrefix: "missing")
    }

    nonisolated func serviceStartStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["services", "start", name], proxySettings: proxySettings, taskPrefix: "svc_start")
    }

    nonisolated func serviceStopStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["services", "stop", name], proxySettings: proxySettings, taskPrefix: "svc_stop")
    }

    nonisolated func serviceRestartStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["services", "restart", name], proxySettings: proxySettings, taskPrefix: "svc_restart")
    }

    nonisolated func tapStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["tap", name], proxySettings: proxySettings, taskPrefix: "tap")
    }

    nonisolated func untapStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["untap", name], proxySettings: proxySettings, taskPrefix: "untap")
    }
}
