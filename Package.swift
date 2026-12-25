// swift-tools-version: 5.9
//
//  Package.swift
//  MobileSecurity
//

import PackageDescription

let package = Package(
    name: "MobileSecurity",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "MobileSecurity",
            targets: ["MobileSecurity"]
        )
    ],
    targets: [
        .target(
            name: "MobileSecurity",
            path: "Sources/MobileSecurity",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "MobileSecurityTests",
            dependencies: ["MobileSecurity"],
            path: "Tests/MobileSecurityTests"
        )
    ],
    swiftLanguageVersions: [.v5]
)
