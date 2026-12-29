import Foundation

/// Resolves the special `--destination booted` value to a concrete
/// `xcodebuild` destination for the iOS simulator that is already booted.
///
/// `xcodebuild` has no "the booted simulator" destination, and a name such as
/// `name=iPhone 17` is ambiguous as soon as several iOS runtimes are
/// installed ("must match exactly one simulator"). A simulator's UDID is
/// unique, so the resolved destination is `platform=iOS Simulator,id=<UDID>`.
///
/// Any other destination string is returned unchanged.
enum SimulatorDestination {
    static let bootedKeyword = "booted"

    /// A booted iOS simulator, as reported by `simctl`.
    struct BootedDevice: Equatable {
        var udid: String
        var name: String
        var runtime: String
    }

    /// Returns `destination` untouched unless it is `booted`, in which case
    /// it asks `simctl` which iOS simulator is booted.
    static func resolve(_ destination: String) throws -> String {
        guard destination.trimmingCharacters(in: .whitespaces).lowercased() == bootedKeyword else {
            return destination
        }
        let result = try ProcessRunner.run(
            tool: "xcrun",
            arguments: ["simctl", "list", "devices", "booted", "--json"],
            streamOutput: false
        )
        guard result.exitCode == 0 else {
            throw SwiftCoverageError.usage(
                "Could not list simulators to resolve --destination booted: "
                    + result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return try resolvedDestination(fromSimctlJSON: Data(result.stdout.utf8))
    }

    /// Pure resolution step, split out so it can be tested without a simulator.
    static func resolvedDestination(fromSimctlJSON data: Data) throws -> String {
        let devices = try bootedDevices(fromSimctlJSON: data)
        switch devices.count {
        case 0:
            throw SwiftCoverageError.usage(
                "--destination booted: no iOS simulator is booted. Boot one first "
                    + "(`xcrun simctl boot <udid>`, or open it from Xcode), "
                    + "or name a destination, e.g. 'platform=iOS Simulator,name=iPhone 17,OS=latest'."
            )
        case 1:
            return "platform=iOS Simulator,id=\(devices[0].udid)"
        default:
            let list = devices.map { "  \($0.udid)  \($0.name) (\($0.runtime))" }.joined(separator: "\n")
            throw SwiftCoverageError.usage(
                "--destination booted: \(devices.count) iOS simulators are booted, so \"the booted one\" is "
                    + "ambiguous. Pass one of them explicitly with --destination 'platform=iOS Simulator,id=<UDID>':\n"
                    + list
            )
        }
    }

    /// Parses `xcrun simctl list devices booted --json`, keeping only iOS
    /// simulators (a booted watchOS or tvOS simulator can't run an iOS scheme).
    static func bootedDevices(fromSimctlJSON data: Data) throws -> [BootedDevice] {
        struct Listing: Decodable {
            struct Device: Decodable {
                var udid: String
                var name: String
                var state: String
            }
            var devices: [String: [Device]]
        }

        let listing: Listing
        do {
            listing = try JSONDecoder().decode(Listing.self, from: data)
        } catch {
            throw SwiftCoverageError.usage(
                "Could not read `xcrun simctl list devices --json` output to resolve --destination booted."
            )
        }

        return listing.devices
            .filter { $0.key.contains(".iOS-") }
            .flatMap { runtime, devices in
                devices
                    .filter { $0.state == "Booted" }
                    .map { BootedDevice(udid: $0.udid, name: $0.name, runtime: runtimeName(runtime)) }
            }
            .sorted { ($0.runtime, $0.name, $0.udid) < ($1.runtime, $1.name, $1.udid) }
    }

    /// `com.apple.CoreSimulator.SimRuntime.iOS-27-2` -> `iOS 27.2`.
    private static func runtimeName(_ identifier: String) -> String {
        let suffix = identifier.split(separator: ".").last.map(String.init) ?? identifier
        let parts = suffix.split(separator: "-").map(String.init)
        guard parts.count >= 2 else { return suffix }
        return parts[0] + " " + parts.dropFirst().joined(separator: ".")
    }
}
