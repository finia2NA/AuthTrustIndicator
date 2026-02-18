import XCTest
import AuthTrustCore

final class AuthProcessDetectorTests: XCTestCase {
    func testDetectsTrustedSecurityAgentLaunch() {
        let detector = AuthProcessDetector()

        let securityAgent = ObservedApplication(
            processIdentifier: 4242,
            bundleIdentifier: "com.apple.SecurityAgent",
            localizedName: "SecurityAgent",
            executablePath: "/System/Library/CoreServices/SecurityAgent.app/Contents/MacOS/SecurityAgent"
        )

        let inserted = detector.handleLaunch(securityAgent)

        XCTAssertTrue(inserted)
        XCTAssertEqual(detector.currentState, .authInProgress(pid: 4242))
    }

    func testRejectsSecurityAgentNameFromUntrustedPath() {
        let detector = AuthProcessDetector()

        let fakePrompt = ObservedApplication(
            processIdentifier: 1337,
            bundleIdentifier: nil,
            localizedName: "SecurityAgent",
            executablePath: "/tmp/evil/SecurityAgent"
        )

        let inserted = detector.handleLaunch(fakePrompt)

        XCTAssertFalse(inserted)
        XCTAssertEqual(detector.currentState, .idle)
    }

    func testReturnsToIdleWhenTrackedAuthProcessTerminates() {
        let detector = AuthProcessDetector()

        let securityAgent = ObservedApplication(
            processIdentifier: 777,
            bundleIdentifier: "com.apple.SecurityAgent",
            localizedName: "SecurityAgent",
            executablePath: "/System/Library/CoreServices/SecurityAgent.app/Contents/MacOS/SecurityAgent"
        )

        _ = detector.handleLaunch(securityAgent)
        let removed = detector.handleTermination(pid: 777)

        XCTAssertTrue(removed)
        XCTAssertEqual(detector.currentState, .idle)
    }
}
