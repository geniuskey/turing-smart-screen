// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "turing-dashboard",
    platforms: [.macOS(.v13)],
    targets: [.executableTarget(name: "turing-dashboard", path: "Sources/TuringDashboard")]
)
