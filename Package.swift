// swift-tools-version: 5.10
import PackageDescription

let package = Package(name: "TreeMap", platforms: [.macOS(.v14)], targets: [
    .executableTarget(name: "TreeMap"),
    .testTarget(name: "TreeMapTests", dependencies: ["TreeMap"])
])
