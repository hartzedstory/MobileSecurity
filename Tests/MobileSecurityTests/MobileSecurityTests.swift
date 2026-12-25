//
//  MobileSecurityTests.swift
//  MobileSecurityTests
//

import XCTest
@testable import MobileSecurity

final class IntegrityCheckTests: XCTestCase {

    func testAllContainsEveryCheck() {
        let individual: [IntegrityCheck] = [
            .simulator, .sideloaded, .suspiciousApps, .suspiciousSystemPaths,
            .writableSystemPaths, .suspiciousSymlinks, .injectedLibraries, .forkable
        ]
        for check in individual {
            XCTAssertTrue(IntegrityCheck.all.contains(check))
        }
    }

    func testDeviceExcludesOnlySimulator() {
        XCTAssertFalse(IntegrityCheck.device.contains(.simulator))
        XCTAssertEqual(IntegrityCheck.device.union(.simulator), .all)
    }

    func testEveryViolationMapsBackToACheckInAll() {
        for violation in IntegrityViolationType.allCases where violation != .unknown {
            XCTAssertTrue(
                IntegrityCheck.all.contains(violation.check),
                "\(violation.rawValue) is not covered by IntegrityCheck.all"
            )
        }
    }

    func testUnknownMapsToNoCheck() {
        XCTAssertTrue(IntegrityViolationType.unknown.check.isEmpty)
    }
}

final class IntegrityViolationTests: XCTestCase {

    func testSecuredIsSecure() {
        XCTAssertTrue(IntegrityViolation.secured.isSecure)
        XCTAssertNil(IntegrityViolation.secured.violationType)
    }

    func testInsecureCarriesItsType() {
        let result = IntegrityViolation.insecure(.injectedLibrary)
        XCTAssertFalse(result.isSecure)
        XCTAssertEqual(result.violationType, .injectedLibrary)
    }

    func testEveryViolationHasANonEmptyLocalizedMessage() {
        for violation in IntegrityViolationType.allCases {
            let message = violation.message
            XCTAssertFalse(message.isEmpty)
            XCTAssertNotEqual(
                message, "MobileSecurity.violation.\(violation.rawValue)",
                "Missing localization for \(violation.rawValue)"
            )
        }
    }

    func testReportWithoutViolationsIsSecure() {
        let report = IntegrityReport(violations: [], checksPerformed: .all)
        XCTAssertTrue(report.isSecure)
        XCTAssertNil(report.firstViolation)
    }

    func testReportSurfacesFirstViolation() {
        let report = IntegrityReport(violations: [.simulator, .forkable], checksPerformed: .all)
        XCTAssertFalse(report.isSecure)
        XCTAssertEqual(report.firstViolation, .simulator)
    }
}

final class IntegrityProbeTests: XCTestCase {

    private let integrity = Integrity()

    func testSimulatorProbeMatchesBuildEnvironment() {
        #if targetEnvironment(simulator)
        XCTAssertTrue(integrity.isSimulator())
        #else
        XCTAssertFalse(integrity.isSimulator())
        #endif
    }

    /// The probe writes into `/private` to see whether the sandbox holds. It must
    /// never leave the file behind, whichever way the write goes.
    func testWritableSystemPathProbeLeavesNoResidue() {
        let before = (try? FileManager.default.contentsOfDirectory(atPath: "/private")) ?? []
        _ = integrity.hasWritableSystemPath()
        let after = (try? FileManager.default.contentsOfDirectory(atPath: "/private")) ?? []
        XCTAssertEqual(Set(before), Set(after))
    }

    func testSkippingEveryCheckReportsSecure() {
        XCTAssertTrue(integrity.evaluate(checks: []).isSecure)
        XCTAssertTrue(integrity.audit(checks: []).isSecure)
    }

    func testAuditRecordsRequestedChecks() {
        let report = integrity.audit(checks: [.simulator])
        XCTAssertEqual(report.checksPerformed, [.simulator])
        #if targetEnvironment(simulator)
        XCTAssertEqual(report.violations, [.simulator])
        #else
        XCTAssertEqual(report.violations, [])
        #endif
    }

    func testEvaluateAndAuditAgreeOnTheFirstViolation() {
        let checks: IntegrityCheck = .all
        XCTAssertEqual(
            integrity.evaluate(checks: checks).violationType,
            integrity.audit(checks: checks).firstViolation
        )
    }
}

final class ConfigurationTests: XCTestCase {

    override func tearDown() {
        MobileSecurity.configuration = MobileSecurityConfiguration()
        super.tearDown()
    }

    func testDefaultsAreSafe() {
        let configuration = MobileSecurityConfiguration()
        XCTAssertEqual(configuration.checks, .all)
        if case .report = configuration.violationPolicy {} else {
            XCTFail("The default policy must not terminate the host app")
        }
        XCTAssertNil(configuration.onViolation)
    }

    func testConfigurationRoundTrips() {
        MobileSecurity.configuration.checks = .device
        MobileSecurity.configuration.violationPolicy = .alert
        XCTAssertEqual(MobileSecurity.configuration.checks, .device)
        if case .alert = MobileSecurity.configuration.violationPolicy {} else {
            XCTFail("Policy did not round-trip")
        }
    }

    func testAlertUsesTheViolationMessageByDefault() {
        let alert = AlertConfiguration()
        XCTAssertEqual(alert.message(for: .sideloaded), IntegrityViolationType.sideloaded.message)
        XCTAssertFalse(alert.title.isEmpty)
        XCTAssertFalse(alert.exitActionTitle.isEmpty)
    }

    func testAlertMessageProviderOverridesTheDefault() {
        let alert = AlertConfiguration(messageProvider: { _ in "custom" })
        XCTAssertEqual(alert.message(for: .sideloaded), "custom")
    }

    func testAlertMessageProviderCanFallBack() {
        let alert = AlertConfiguration(messageProvider: { _ in nil })
        XCTAssertEqual(alert.message(for: .forkable), IntegrityViolationType.forkable.message)
    }
}
