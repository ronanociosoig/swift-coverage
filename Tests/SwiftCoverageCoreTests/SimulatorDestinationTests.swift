import XCTest

@testable import SwiftCoverageCore

/// `--destination booted` resolution, tested against canned `simctl` JSON so it
/// doesn't depend on which simulators the machine running the tests has booted.
final class SimulatorDestinationTests: XCTestCase {
    private func listing(_ runtimes: [String: [(udid: String, name: String, state: String)]]) -> Data {
        let devices = runtimes.mapValues { devices in
            devices.map { ["udid": $0.udid, "name": $0.name, "state": $0.state] }
        }
        return try! JSONSerialization.data(withJSONObject: ["devices": devices])
    }

    private func usageMessage(_ block: () throws -> String) -> String? {
        do {
            _ = try block()
            return nil
        } catch SwiftCoverageError.usage(let message) {
            return message
        } catch {
            return "unexpected error: \(error)"
        }
    }

    func testOneBootedIOSSimulatorResolvesToItsUDID() throws {
        let data = listing([
            "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
                (udid: "AAAA", name: "iPhone 17", state: "Booted"),
                (udid: "BBBB", name: "iPhone 17 Pro", state: "Shutdown"),
            ]
        ])
        XCTAssertEqual(
            try SimulatorDestination.resolvedDestination(fromSimctlJSON: data),
            "platform=iOS Simulator,id=AAAA"
        )
    }

    func testNoBootedSimulatorIsAUsageErrorThatSuggestsWhatToDo() {
        let data = listing([
            "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [(udid: "AAAA", name: "iPhone 17", state: "Shutdown")]
        ])
        let message = usageMessage { try SimulatorDestination.resolvedDestination(fromSimctlJSON: data) }
        XCTAssertNotNil(message)
        XCTAssertTrue(message?.contains("no iOS simulator is booted") == true, message ?? "")
        XCTAssertTrue(message?.contains("OS=latest") == true, message ?? "")
    }

    func testSeveralBootedSimulatorsAreAmbiguousAndAreListed() {
        let data = listing([
            "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [(udid: "AAAA", name: "iPhone 17", state: "Booted")],
            "com.apple.CoreSimulator.SimRuntime.iOS-27-1": [(udid: "BBBB", name: "iPad Air", state: "Booted")],
        ])
        let message = usageMessage { try SimulatorDestination.resolvedDestination(fromSimctlJSON: data) }
        XCTAssertTrue(message?.contains("2 iOS simulators are booted") == true, message ?? "")
        XCTAssertTrue(message?.contains("AAAA") == true && message?.contains("BBBB") == true, message ?? "")
        XCTAssertTrue(message?.contains("iOS 27.2") == true, message ?? "")
    }

    func testBootedNonIOSSimulatorsAreIgnored() throws {
        let data = listing([
            "com.apple.CoreSimulator.SimRuntime.watchOS-11-0": [(udid: "WATCH", name: "Apple Watch", state: "Booted")],
            "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [(udid: "AAAA", name: "iPhone 17", state: "Booted")],
        ])
        XCTAssertEqual(
            try SimulatorDestination.resolvedDestination(fromSimctlJSON: data),
            "platform=iOS Simulator,id=AAAA"
        )
    }

    func testUnreadableSimctlOutputIsAUsageError() {
        let message = usageMessage {
            try SimulatorDestination.resolvedDestination(fromSimctlJSON: Data("not json".utf8))
        }
        XCTAssertTrue(message?.contains("Could not read") == true, message ?? "")
    }

    func testAnyOtherDestinationIsPassedThroughUntouched() throws {
        let explicit = "platform=iOS Simulator,name=iPhone 17,OS=27.2"
        XCTAssertEqual(try SimulatorDestination.resolve(explicit), explicit)
    }
}
