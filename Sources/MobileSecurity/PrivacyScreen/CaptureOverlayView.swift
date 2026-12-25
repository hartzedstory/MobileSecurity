//
//  CaptureOverlayView.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

#if canImport(UIKit) && !os(watchOS)
import UIKit

/// The blurred cover for a screen recording or a screen mirror.
///
/// Constraints hold the cover in position. Thus it stays correct after a
/// rotation, and in split view and Stage Manager.
final class CaptureOverlayView: UIVisualEffectView {

    init(message: String?, image: UIImage?, blurStyle: UIBlurEffect.Style) {
        super.init(effect: UIBlurEffect(style: blurStyle))
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = true
        accessibilityViewIsModal = true
        buildContent(message: message, image: image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func pin(to host: UIView) {
        host.addSubview(self)
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: host.topAnchor),
            bottomAnchor.constraint(equalTo: host.bottomAnchor),
            leadingAnchor.constraint(equalTo: host.leadingAnchor),
            trailingAnchor.constraint(equalTo: host.trailingAnchor)
        ])
    }

    private func buildContent(message: String?, image: UIImage?) {
        guard message != nil || image != nil else { return }

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        if let image {
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFit
            imageView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                imageView.widthAnchor.constraint(equalToConstant: 120),
                imageView.heightAnchor.constraint(equalToConstant: 120)
            ])
            stack.addArrangedSubview(imageView)
        }

        if let message {
            let label = UILabel()
            label.text = message
            label.font = .preferredFont(forTextStyle: .headline)
            label.adjustsFontForContentSizeCategory = true
            // `.label` follows light mode and dark mode.
            label.textColor = .label
            label.numberOfLines = 0
            label.textAlignment = .center
            stack.addArrangedSubview(label)
        }

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -24)
        ])
    }
}

#endif
