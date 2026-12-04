// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Rig2Mac",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Rig2Mac", targets: ["Rig2Mac"]),
        .executable(name: "rigolprobe", targets: ["rigolprobe"]),
    ],
    targets: [
        // SCPI protocol, scope data parsing, measurements, demo scope.
        .target(name: "ScopeCore"),
        // The SwiftUI app.
        .executableTarget(name: "Rig2Mac", dependencies: ["ScopeCore"]),
        // Command-line tool to check the connection to the scope.
        .executableTarget(name: "rigolprobe", dependencies: ["ScopeCore"]),
        // Self-checks for ScopeCore logic (XCTest/Testing are not available without Xcode).
        .executableTarget(name: "selftest", dependencies: ["ScopeCore"], path: "Tests/selftest"),
    ]
)
