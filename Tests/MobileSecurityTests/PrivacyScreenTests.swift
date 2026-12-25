//
//  PrivacyScreenTests.swift
//  MobileSecurityTests
//

import XCTest
@testable import MobileSecurity

#if canImport(UIKit) && !os(watchOS)
import UIKit

// MARK: - Constraint preservation

@MainActor
final class ConstraintStoreTests: XCTestCase {

    /// Makes a `parent` with a `child` that constraints put at (10, 20, 30, 40).
    private func makeHierarchy() -> (parent: UIView, child: UIView, pins: [NSLayoutConstraint]) {
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let child = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)

        let pins = [
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: 10),
            child.topAnchor.constraint(equalTo: parent.topAnchor, constant: 20)
        ]
        NSLayoutConstraint.activate(pins + [
            child.widthAnchor.constraint(equalToConstant: 30),
            child.heightAnchor.constraint(equalToConstant: 40)
        ])
        parent.layoutIfNeeded()

        return (parent, child, pins)
    }

    func testHierarchyIsLaidOutByConstraints() {
        let (_, child, _) = makeHierarchy()
        XCTAssertEqual(child.frame, CGRect(x: 10, y: 20, width: 30, height: 40))
    }

    func testCaptureCollectsTheAncestorConstraints() {
        let (parent, child, _) = makeHierarchy()

        let store = ConstraintStore(root: parent)
        store.capture(for: [child])

        XCTAssertFalse(store.isEmpty, "The leading and top pins are held by the parent.")
    }

    /// The canvas is in the parent. Thus the constraints stay active.
    func testConstraintsSurviveReparentingInsideTheSameTree() {
        let (parent, child, pins) = makeHierarchy()
        let canvas = UIView(frame: parent.bounds)
        parent.addSubview(canvas)

        canvas.addSubview(child)
        parent.layoutIfNeeded()

        XCTAssertTrue(pins.allSatisfy { $0.isActive })
        XCTAssertEqual(child.frame, CGRect(x: 10, y: 20, width: 30, height: 40))
    }

    /// The view needs the frame layout in the canvas. The constraints that
    /// stayed active then fight that layout.
    func testFrameModeCompetesWithSurvivingConstraints() {
        let (parent, child, _) = makeHierarchy()
        let canvas = UIView(frame: parent.bounds)
        parent.addSubview(canvas)
        canvas.addSubview(child)

        child.translatesAutoresizingMaskIntoConstraints = true
        child.frame = canvas.bounds
        parent.layoutIfNeeded()

        XCTAssertEqual(child.frame, canvas.bounds,
                       "The pins lost, so the view no longer sits where it was placed.")
    }

    func testDeactivateThenReactivateRestoresTheLayout() {
        let (parent, child, pins) = makeHierarchy()
        let store = ConstraintStore(root: parent)
        store.capture(for: [child])

        let canvas = UIView(frame: parent.bounds)
        parent.addSubview(canvas)

        // What attach does: switch the pins off, then lay the view out by frame.
        store.deactivate()
        canvas.addSubview(child)
        child.translatesAutoresizingMaskIntoConstraints = true
        child.frame = canvas.bounds
        parent.layoutIfNeeded()
        XCTAssertTrue(pins.allSatisfy { !$0.isActive })

        // What detach does: put the view back, then switch the pins on again.
        parent.insertSubview(child, at: 0)
        child.translatesAutoresizingMaskIntoConstraints = false
        store.reactivate()
        parent.layoutIfNeeded()

        XCTAssertTrue(pins.allSatisfy { $0.isActive })
        XCTAssertEqual(child.frame, CGRect(x: 10, y: 20, width: 30, height: 40))
    }

    func testReactivateSkipsAViewThatLeftTheHierarchy() {
        let (parent, child, _) = makeHierarchy()
        let store = ConstraintStore(root: parent)
        store.capture(for: [child])

        child.removeFromSuperview()

        // Must not trap: the item has no common ancestor with the parent.
        store.reactivate()
    }

    func testSubstitutesReplaceTheViewWithTheField() {
        let (parent, child, _) = makeHierarchy()
        let store = ConstraintStore(root: parent)
        store.capture(for: [child])

        let field = UIView()
        field.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(field)

        let substitutes = store.substitutes(replacing: child, with: field)
        XCTAssertEqual(substitutes.count, 2)

        NSLayoutConstraint.activate(substitutes + [
            field.widthAnchor.constraint(equalToConstant: 30),
            field.heightAnchor.constraint(equalToConstant: 40)
        ])
        parent.layoutIfNeeded()

        XCTAssertEqual(field.frame, CGRect(x: 10, y: 20, width: 30, height: 40),
                       "The field takes the position the wrapped view had.")
    }
}

// MARK: - Attach and detach

@MainActor
final class SecurityTextFieldTests: XCTestCase {

    private let placed = CGRect(x: 10, y: 20, width: 30, height: 40)

    /// Makes a `parent` with a `child` that constraints put at ``placed``.
    private func makeHierarchy() -> (parent: UIView, child: UIView, pins: [NSLayoutConstraint]) {
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let child = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)

        let pins = [
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: 10),
            child.topAnchor.constraint(equalTo: parent.topAnchor, constant: 20)
        ]
        NSLayoutConstraint.activate(pins + [
            child.widthAnchor.constraint(equalToConstant: 30),
            child.heightAnchor.constraint(equalToConstant: 40)
        ])
        parent.layoutIfNeeded()
        return (parent, child, pins)
    }

    /// UIKit makes the canvas late. Give it one run loop.
    private func settle() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }

    func testWrappingTakesOverTheViewsGeometry() {
        let (parent, child, pins) = makeHierarchy()
        let field = SecurityTextField()

        field.attach(wrapping: child)
        settle()
        parent.layoutIfNeeded()

        XCTAssertTrue(field.isAttached)
        XCTAssertTrue(pins.allSatisfy { !$0.isActive }, "The pins moved onto the field.")
        XCTAssertEqual(field.frame, placed, "The field stands exactly where the view stood.")
        XCTAssertFalse(child.isDescendant(of: parent) && child.superview === parent)
    }

    func testDetachRestoresThePositionAndTheConstraints() {
        let (parent, child, pins) = makeHierarchy()
        let field = SecurityTextField()

        field.attach(wrapping: child)
        settle()
        field.detach()
        parent.layoutIfNeeded()

        XCTAssertFalse(field.isAttached)
        XCTAssertNil(field.superview)
        XCTAssertTrue(child.superview === parent)
        XCTAssertEqual(parent.subviews.firstIndex(of: child), 0)
        XCTAssertTrue(pins.allSatisfy { $0.isActive })
        XCTAssertEqual(child.frame, placed)
    }

    func testWrappingAFrameBasedViewKeepsItsFrame() {
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let child = UIView(frame: placed)
        parent.addSubview(child)

        let field = SecurityTextField()
        field.attach(wrapping: child)
        settle()
        parent.layoutIfNeeded()

        XCTAssertEqual(field.frame, placed)

        field.detach()
        parent.layoutIfNeeded()
        XCTAssertEqual(child.frame, placed)
        XCTAssertTrue(child.superview === parent)
    }

    func testCoveringAContainerKeepsItsChildrenLaidOut() {
        let (container, child, pins) = makeHierarchy()
        let field = SecurityTextField()

        field.attach(coveringChildrenOf: container)
        settle()
        container.layoutIfNeeded()

        XCTAssertTrue(field.isAttached)
        XCTAssertTrue(pins.allSatisfy { $0.isActive },
                      "The canvas is inside the container, so the pins still resolve.")
        XCTAssertEqual(child.frame, placed)
        XCTAssertFalse(child.superview === container)
    }

    func testDetachReturnsTheContainersChildren() {
        let (container, child, pins) = makeHierarchy()
        let field = SecurityTextField()

        field.attach(coveringChildrenOf: container)
        settle()
        field.detach()
        container.layoutIfNeeded()

        XCTAssertTrue(child.superview === container)
        XCTAssertNil(field.superview)
        XCTAssertTrue(pins.allSatisfy { $0.isActive })
        XCTAssertEqual(child.frame, placed)
    }

    func testAttachingTwiceIsRefused() {
        let (_, child, _) = makeHierarchy()
        let field = SecurityTextField()

        field.attach(wrapping: child)
        settle()
        let superviewAfterFirst = field.superview

        field.attach(wrapping: child)
        settle()

        XCTAssertTrue(field.superview === superviewAfterFirst)
    }
}

// MARK: - One controller per target

@MainActor
final class PrivacyScreenRegistryTests: XCTestCase {

    /// Records the target but moves no view. Thus the test examines the
    /// registry and not the secure canvas.
    private let configuration = PrivacyScreenConfiguration(blocksScreenCapture: false)

    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run { PrivacyScreen.disableSecurity() }
    }

    func testTwoTargetsAreProtectedIndependently() {
        let first = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let second = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))

        PrivacyScreen.enableSecurity(at: first, configuration: configuration)
        PrivacyScreen.enableSecurity(at: second, configuration: configuration)

        XCTAssertTrue(PrivacyScreen.isEnabled(at: first))
        XCTAssertTrue(PrivacyScreen.isEnabled(at: second))
        XCTAssertEqual(PrivacyScreen.protectedTargetCount, 2)
    }

    /// Each target must keep its own protection.
    func testDisablingOneTargetLeavesTheOther() {
        let window = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let card = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))

        PrivacyScreen.enableSecurity(at: window, configuration: configuration)
        PrivacyScreen.enableSecurity(at: card, configuration: configuration)

        PrivacyScreen.disableSecurity(at: card)

        XCTAssertFalse(PrivacyScreen.isEnabled(at: card))
        XCTAssertTrue(PrivacyScreen.isEnabled(at: window))
        XCTAssertEqual(PrivacyScreen.protectedTargetCount, 1)
    }

    func testEnablingTheSameTargetTwiceAddsOneProtection() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))

        PrivacyScreen.enableSecurity(at: view, configuration: configuration)
        PrivacyScreen.enableSecurity(at: view, configuration: configuration)

        XCTAssertEqual(PrivacyScreen.protectedTargetCount, 1)
    }

    func testDisableSecurityRemovesEveryTarget() {
        let first = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let second = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))

        PrivacyScreen.enableSecurity(at: first, configuration: configuration)
        PrivacyScreen.enableSecurity(at: second, configuration: configuration)

        PrivacyScreen.disableSecurity()

        XCTAssertFalse(PrivacyScreen.isEnabled)
        XCTAssertEqual(PrivacyScreen.protectedTargetCount, 0)
    }

    func testAViewControllerAndItsViewAreTheSameTarget() {
        let viewController = UIViewController()
        viewController.loadViewIfNeeded()

        PrivacyScreen.enableSecurity(at: viewController, configuration: configuration)

        XCTAssertTrue(PrivacyScreen.isEnabled(at: viewController))
        XCTAssertTrue(PrivacyScreen.isEnabled(at: viewController.view))

        PrivacyScreen.disableSecurity(at: viewController)

        XCTAssertFalse(PrivacyScreen.isEnabled(at: viewController))
        XCTAssertEqual(PrivacyScreen.protectedTargetCount, 0)
    }

    func testAnUnknownTargetReportsNotEnabled() {
        let stranger = UIView()
        XCTAssertFalse(PrivacyScreen.isEnabled(at: stranger))
    }
}

// MARK: - Observer tokens

final class ObserverTokensTests: XCTestCase {

    func testRemoveAllEmptiesTheBox() {
        let tokens = ObserverTokens()
        XCTAssertTrue(tokens.isEmpty)

        tokens.append(
            NotificationCenter.default.addObserver(
                forName: Notification.Name("MobileSecurityTest"),
                object: nil,
                queue: nil
            ) { _ in }
        )
        XCTAssertFalse(tokens.isEmpty)

        tokens.removeAll()
        XCTAssertTrue(tokens.isEmpty)
    }

    /// A controller is released without `disable()` when its target view is
    /// released. The box must remove its tokens.
    func testReleaseStopsDelivery() {
        final class Counter { var value = 0 }

        let name = Notification.Name("MobileSecurityReleaseTest")
        let counter = Counter()

        var tokens: ObserverTokens? = ObserverTokens()
        tokens?.append(
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
                counter.value += 1
            }
        )

        NotificationCenter.default.post(name: name, object: nil)
        XCTAssertEqual(counter.value, 1)

        tokens = nil
        NotificationCenter.default.post(name: name, object: nil)
        XCTAssertEqual(counter.value, 1, "The observer was removed when the box was released.")
    }
}

#endif
