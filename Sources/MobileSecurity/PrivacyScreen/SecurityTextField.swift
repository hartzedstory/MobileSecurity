//
//  SecurityTextField.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// The data that `detach()` needs to undo an attach.
///
/// All the references are weak. A strong reference would keep the protected
/// views in memory for the life of the process.
final class PrivacyAttachment {

    enum Style {
        /// The field holds all the children of a container.
        case container
        /// The field holds one view.
        case wrapped
    }

    let style: Style

    /// The container. Style `container` only.
    private(set) weak var container: UIView?

    /// The view in the canvas. Style `wrapped` only.
    private(set) weak var view: UIView?

    /// The parent of that view. Style `wrapped` only.
    private(set) weak var superview: UIView?

    let index: Int
    let frame: CGRect
    let autoresizingMask: UIView.AutoresizingMask
    let translatesAutoresizing: Bool

    init(container: UIView) {
        self.style = .container
        self.container = container
        self.index = 0
        self.frame = .zero
        self.autoresizingMask = []
        self.translatesAutoresizing = true
    }

    init(
        view: UIView,
        superview: UIView,
        index: Int,
        frame: CGRect,
        autoresizingMask: UIView.AutoresizingMask,
        translatesAutoresizing: Bool
    ) {
        self.style = .wrapped
        self.view = view
        self.superview = superview
        self.index = index
        self.frame = frame
        self.autoresizingMask = autoresizingMask
        self.translatesAutoresizing = translatesAutoresizing
    }
}

/// A `UITextField` with a secure canvas.
///
/// The system keeps this canvas out of a screenshot and a screen recording.
/// The field moves the protected views into the canvas. Thus the views get the
/// same protection.
final class SecurityTextField: UITextField {

    private(set) var attachment: PrivacyAttachment?
    private var pendingWork: DispatchWorkItem?

    /// The constraints of the parent. Refer to ``ConstraintStore``.
    private var constraintStore: ConstraintStore?

    /// The constraints that put the field in the position of the view.
    private var substituteConstraints: [NSLayoutConstraint] = []

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        isSecureTextEntry = true
        isUserInteractionEnabled = true
        tintColor = .clear
        backgroundColor = .clear
        borderStyle = .none
        delegate = self
        // Keep the field out of the accessibility tree.
        isAccessibilityElement = false
        autocorrectionType = .no
        spellCheckingType = .no
    }

    /// The secure canvas of the system.
    private var secureCanvas: UIView? {
        subviews.first
    }

    var isAttached: Bool { attachment != nil }

    // MARK: - Attach

    /// Moves all the children of `container` into the secure canvas.
    ///
    /// Use this for a `UIWindow` or for the root view of a view controller.
    func attach(coveringChildrenOf container: UIView) {
        guard attachment == nil, superview == nil else { return }

        let children = container.subviews

        frame = container.bounds
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        translatesAutoresizingMaskIntoConstraints = true
        container.addSubview(self)

        withSecureCanvas(fallback: { [weak self] in self?.cancelAttach() }) { [weak self] canvas in
            guard let self else { return }
            self.prepare(canvas, tintColor: container.tintColor)
            children
                .filter { $0 !== self }
                .forEach { canvas.addSubview($0) }

            // The canvas is in the container. Thus the constraints stay correct.
            self.attachment = PrivacyAttachment(container: container)
        }
    }

    /// Puts one view in the secure canvas. The view keeps its position.
    func attach(wrapping view: UIView) {
        guard attachment == nil, superview == nil else { return }
        guard let parent = view.superview else { return }

        let index = parent.subviews.firstIndex(of: view) ?? parent.subviews.count
        let originalFrame = view.frame
        let originalMask = view.autoresizingMask
        let originalTranslates = view.translatesAutoresizingMaskIntoConstraints

        let store = ConstraintStore(root: parent)
        store.capture(for: [view])

        frame = originalFrame
        autoresizingMask = originalMask
        translatesAutoresizingMaskIntoConstraints = true
        parent.insertSubview(self, at: index)

        withSecureCanvas(fallback: { [weak self] in self?.cancelAttach() }) { [weak self] canvas in
            guard let self else { return }
            self.prepare(canvas, tintColor: parent.tintColor)

            // The constraints of the parent stay active after the move. They
            // then fight the frame layout in the canvas. Move them to the field.
            let substitutes = store.substitutes(replacing: view, with: self)
            store.deactivate()
            if !substitutes.isEmpty {
                self.translatesAutoresizingMaskIntoConstraints = false

                // The field has no size of its own. Give it the size of the
                // view. A copied constraint has a higher priority and wins.
                let size = self.sizeConstraints(originalFrame.size, priority: UILayoutPriority(999))
                let installed = substitutes + size
                NSLayoutConstraint.activate(installed)
                self.substituteConstraints = installed

                // Calculate the new frame before the canvas copies it.
                parent.layoutIfNeeded()
                canvas.frame = self.bounds
            }

            canvas.addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = true
            view.frame = canvas.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

            self.constraintStore = store
            self.attachment = PrivacyAttachment(
                view: view,
                superview: parent,
                index: index,
                frame: originalFrame,
                autoresizingMask: originalMask,
                translatesAutoresizing: originalTranslates
            )
        }
    }

    // MARK: - Detach

    /// Puts the views back in their initial positions.
    func detach() {
        pendingWork?.cancel()
        pendingWork = nil

        NSLayoutConstraint.deactivate(substituteConstraints)
        substituteConstraints = []

        guard let attachment else {
            removeFromSuperview()
            constraintStore = nil
            return
        }

        switch attachment.style {
        case .container:
            // The constraints stayed active. They are correct again.
            if let canvas = secureCanvas, let container = attachment.container {
                canvas.subviews.forEach { container.addSubview($0) }
            }

        case .wrapped:
            if let view = attachment.view, let parent = attachment.superview {
                let safeIndex = min(attachment.index, parent.subviews.count)
                parent.insertSubview(view, at: safeIndex)
                // Set the layout mode before the constraints. This prevents a conflict.
                view.translatesAutoresizingMaskIntoConstraints = attachment.translatesAutoresizing
                view.autoresizingMask = attachment.autoresizingMask
                view.frame = attachment.frame
            }
        }

        // The view is back in its parent. Give the constraints back to the view.
        constraintStore?.reactivate()
        constraintStore = nil

        self.attachment = nil
        removeFromSuperview()
    }

    // MARK: - Helpers

    /// Stops an attach that did not complete. Only the field is removed.
    private func cancelAttach() {
        constraintStore = nil
        removeFromSuperview()
    }

    /// Width and height constraints for the field.
    private func sizeConstraints(_ size: CGSize, priority: UILayoutPriority) -> [NSLayoutConstraint] {
        let constraints = [
            widthAnchor.constraint(equalToConstant: size.width),
            heightAnchor.constraint(equalToConstant: size.height)
        ]
        constraints.forEach { $0.priority = priority }
        return constraints
    }

    private func prepare(_ canvas: UIView, tintColor: UIColor?) {
        canvas.isUserInteractionEnabled = true
        canvas.frame = bounds
        canvas.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        canvas.translatesAutoresizingMaskIntoConstraints = true
        canvas.tintColor = tintColor
    }

    /// Runs `body` when the secure canvas is available.
    ///
    /// UIKit makes the canvas late. Thus it can be absent after `addSubview`.
    /// This method tries again on the next run loop before it calls `fallback`.
    private func withSecureCanvas(fallback: @escaping () -> Void, _ body: @escaping (UIView) -> Void) {
        layoutIfNeeded()

        if let canvas = secureCanvas {
            body(canvas)
            return
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingWork = nil
            self.layoutIfNeeded()
            if let canvas = self.secureCanvas {
                body(canvas)
            } else {
                fallback()
            }
        }
        pendingWork = work
        DispatchQueue.main.async(execute: work)
    }
}

// MARK: - UITextFieldDelegate

extension SecurityTextField: UITextFieldDelegate {
    /// The field only holds other views. It must not get the keyboard focus.
    func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool {
        false
    }
}

// MARK: - Constraint preservation

/// Keeps the constraints that a parent applies to a view in the secure canvas.
///
/// These constraints stay active after the move. They then fight the frame
/// layout in the canvas. The store switches them off during the protection,
/// and switches them on again at detach.
final class ConstraintStore {

    private weak var root: UIView?
    private var constraints: [NSLayoutConstraint] = []

    init(root: UIView?) {
        self.root = root
    }

    var isEmpty: Bool { constraints.isEmpty }

    /// Collects the active constraints that `root` or a parent of `root`
    /// applies to one of `views`.
    ///
    /// A constraint that a view applies to itself moves with the view. This
    /// method does not collect it.
    func capture(for views: [UIView]) {
        guard !views.isEmpty else { return }
        let targets = Set(views.map(ObjectIdentifier.init))

        var owner: UIView? = root
        while let current = owner {
            constraints.append(contentsOf: current.constraints.filter { $0.isActive && $0.references(targets) })
            owner = current.superview
        }
    }

    /// Switches every collected constraint off.
    func deactivate() {
        NSLayoutConstraint.deactivate(constraints.filter(\.isActive))
    }

    /// Switches on each collected constraint that is still usable.
    func reactivate() {
        guard let root else { return }
        let usable = constraints.filter { !$0.isActive && $0.isRestorable(within: root) }
        guard !usable.isEmpty else { return }
        NSLayoutConstraint.activate(usable)
    }

    /// Copies of the collected constraints, with `old` replaced by `new`.
    ///
    /// You cannot change the items of an `NSLayoutConstraint`. Thus the method
    /// makes a new constraint.
    func substitutes(replacing old: UIView, with new: UIView) -> [NSLayoutConstraint] {
        constraints.compactMap { $0.copy(replacing: old, with: new) }
    }
}

private extension NSLayoutConstraint {

    func references(_ targets: Set<ObjectIdentifier>) -> Bool {
        if let first = firstItem as? UIView, targets.contains(ObjectIdentifier(first)) { return true }
        if let second = secondItem as? UIView, targets.contains(ObjectIdentifier(second)) { return true }
        return false
    }

    /// `true` if both items are in `root`. Auto Layout then finds a common
    /// parent. A constraint with an absent item causes a trap.
    func isRestorable(within root: UIView) -> Bool {
        for item in [firstItem, secondItem] {
            guard let view = item as? UIView else { continue }
            guard view.isDescendant(of: root) else { return false }
        }
        return firstItem != nil
    }

    func copy(replacing old: UIView, with new: UIView) -> NSLayoutConstraint? {
        guard let firstItem else { return nil }
        let first: Any = (firstItem as? UIView) === old ? new : firstItem
        let second: Any? = (secondItem as? UIView) === old ? new : secondItem

        let substitute = NSLayoutConstraint(
            item: first,
            attribute: firstAttribute,
            relatedBy: relation,
            toItem: second,
            attribute: secondAttribute,
            multiplier: multiplier,
            constant: constant
        )
        substitute.priority = priority
        substitute.identifier = identifier
        return substitute
    }
}

#endif
