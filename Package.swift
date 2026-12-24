// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Bokrd",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "BokrdDomain", targets: ["BokrdDomain"]),
        .library(name: "BokrdExtensionAPI", targets: ["BokrdExtensionAPI"]),
        .library(name: "BokrdRepoDecoder", targets: ["BokrdRepoDecoder"]),
        .library(name: "BokrdData", targets: ["BokrdData"]),
        .library(name: "BokrdDexVM", targets: ["BokrdDexVM"]),
        .library(name: "BokrdAndroidShims", targets: ["BokrdAndroidShims"]),
        .library(name: "BokrdNovelJS", targets: ["BokrdNovelJS"]),
        .library(name: "BokrdJvmHost", targets: ["BokrdJvmHost"]),
        .library(name: "BokrdAppUI", targets: ["BokrdAppUI"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.29.0"),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.7.5"),
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.19")
    ],
    targets: [
        .target(
            name: "BokrdDomain",
            dependencies: []
        ),
        .target(
            name: "BokrdExtensionAPI",
            dependencies: ["BokrdDomain"]
        ),
        .target(
            name: "BokrdRepoDecoder",
            dependencies: ["BokrdDomain", "BokrdExtensionAPI"]
        ),
        .target(
            name: "BokrdData",
            dependencies: [
                "BokrdDomain",
                .product(name: "GRDB", package: "GRDB.swift")
            ]
        ),
        .target(
            name: "BokrdDexVM",
            dependencies: [
                "BokrdExtensionAPI",
                .product(name: "ZIPFoundation", package: "ZIPFoundation")
            ]
        ),
        .target(
            name: "BokrdAndroidShims",
            dependencies: [
                "BokrdDomain",
                "BokrdExtensionAPI",
                "BokrdDexVM",
                .product(name: "SwiftSoup", package: "SwiftSoup")
            ]
        ),
        .target(
            name: "BokrdNovelJS",
            dependencies: [
                "BokrdDomain",
                "BokrdExtensionAPI",
                "BokrdAndroidShims",
                .product(name: "SwiftSoup", package: "SwiftSoup")
            ]
        ),
        .target(
            name: "BokrdJvmHost",
            dependencies: [
                "BokrdDomain",
                "BokrdExtensionAPI"
            ]
        ),
        .target(
            name: "BokrdAppUI",
            dependencies: [
                "BokrdDomain",
                "BokrdData",
                "BokrdExtensionAPI",
                "BokrdRepoDecoder",
                "BokrdAndroidShims",
                "BokrdNovelJS",
                "BokrdJvmHost"
            ]
        ),
        .testTarget(
            name: "BokrdRepoDecoderTests",
            dependencies: ["BokrdDomain", "BokrdRepoDecoder", "BokrdNovelJS"]
        ),
        .testTarget(
            name: "BokrdDataTests",
            dependencies: ["BokrdDomain", "BokrdData"]
        ),
        .testTarget(
            name: "BokrdDexVMTests",
            dependencies: ["BokrdDexVM", "BokrdExtensionAPI"]
        ),
        .testTarget(
            name: "BokrdAndroidShimsTests",
            dependencies: ["BokrdDomain", "BokrdExtensionAPI", "BokrdDexVM", "BokrdAndroidShims"]
        )
    ]
)
