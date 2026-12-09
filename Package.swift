// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "DisplayManage",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DisplayManage",
            path: "Sources/DisplayManage",
            linkerSettings: [.linkedFramework("IOKit")]
        )
    ]
)
