// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CheICalMCP",
    platforms: [
        .macOS(.v15)
    ],
    dependencies: [
        .package(url: "https://github.com/PsychQuant/che-mcp-kit-swift.git", .upToNextMinor(from: "0.3.0"))
    ],
    targets: [
        .target(
            name: "CheICalMCPObjC",
            path: "Sources/CheICalMCPObjC"
        ),
        .executableTarget(
            name: "CheICalMCP",
            dependencies: [
                "CheICalMCPObjC",
                .product(name: "CheMCPKit", package: "che-mcp-kit-swift")
            ],
            path: "Sources/CheICalMCP",
            exclude: ["Info.plist"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/CheICalMCP/Info.plist"
                ])
            ]
        ),
        .target(
            name: "CheICalMCPObjCTestSupport",
            path: "Tests/CheICalMCPObjCTestSupport"
        ),
        .testTarget(
            name: "CheICalMCPTests",
            dependencies: ["CheICalMCP", "CheICalMCPObjC", "CheICalMCPObjCTestSupport"],
            path: "Tests/CheICalMCPTests"
        )
    ]
)
