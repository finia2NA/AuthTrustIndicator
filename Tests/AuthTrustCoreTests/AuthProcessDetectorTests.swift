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

    func testTrustedLoginwindowDoesNotTriggerAuthStateByItself() {
        let detector = AuthProcessDetector()

        let loginwindow = ObservedApplication(
            processIdentifier: 990,
            bundleIdentifier: "com.apple.loginwindow",
            localizedName: "loginwindow",
            executablePath: "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow"
        )

        let inserted = detector.handleLaunch(loginwindow)

        XCTAssertTrue(detector.isTrustedAuthProcess(loginwindow))
        XCTAssertFalse(inserted)
        XCTAssertEqual(detector.currentState, .idle)
    }

    func testRejectsLoginwindowFromUntrustedPath() {
        let detector = AuthProcessDetector()

        let fakeLoginwindow = ObservedApplication(
            processIdentifier: 991,
            bundleIdentifier: "com.apple.loginwindow",
            localizedName: "loginwindow",
            executablePath: "/tmp/fake/loginwindow"
        )

        let inserted = detector.handleLaunch(fakeLoginwindow)

        XCTAssertFalse(inserted)
        XCTAssertEqual(detector.currentState, .idle)
    }
}
