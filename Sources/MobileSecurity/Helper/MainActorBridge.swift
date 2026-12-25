//
//  MainActorBridge.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/27/26.
//

import Foundation

/// Runs a closure on the main thread from a synchronous context.
///
/// Some UIKit reads need the main thread. ``Integrity`` stays synchronous, so
/// an app can examine the device in
/// `application(_:didFinishLaunchingWithOptions:)`. This bridge does not
/// dispatch to a queue that it operates on already.
enum MainActorBridge {

    static func run<T>(_ body: @escaping () -> T) -> T {
        if Thread.isMainThread {
            return body()
        }
        return DispatchQueue.main.sync(execute: body)
    }

    /// Runs `body` on the main actor.
    ///
    /// On iOS 17 and later the method runs `body` immediately on the main
    /// thread. On an older release the method schedules the work.
    static func enqueue(_ body: @escaping @MainActor @Sendable () -> Void) {
        if #available(iOS 17.0, *), Thread.isMainThread {
            MainActor.assumeIsolated(body)
        } else {
            Task { @MainActor in body() }
        }
    }
}
