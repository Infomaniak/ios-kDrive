// swift-tools-version: 5.10
@preconcurrency import PackageDescription

#if TUIST
import ProjectDescription
import ProjectDescriptionHelpers

let packageSettings = PackageSettings(
    productTypes: [
        "Alamofire": .framework,
        "Atlantis": .staticFramework,
        "DesignSystem": .framework,
        "DeviceAssociation": .framework,
        "DifferenceKit": .framework,
        "InAppTwoFactorAuthentication": .framework,
        "AppLock": .framework,
        "IKSnackbar": .framework,
        "InfomaniakBugTracker": .framework,
        "InfomaniakChunking": .framework,
        "InfomaniakConcurrency": .framework,
        "InfomaniakCoreCommonUI": .framework,
        "InfomaniakCoreDB": .framework,
        "InfomaniakCoreSwiftUI": .framework,
        "InfomaniakCoreUIKit": .framework,
        "InfomaniakCoreUIResources": .framework,
        "InfomaniakCore": .framework,
        "InfomaniakDeviceCheck": .framework,
        "InfomaniakDI": .framework,
        "InfomaniakLogin": .framework,
        "InfomaniakNotifications": .framework,
        "InfomaniakOnboarding": .framework,
        "InterAppLogin": .framework,
        "KSuiteUtils": .framework,
        "KSuite": .framework,
        "LocalizeKit": .framework,
        "Lottie": .framework,
        "MaterialOutlinedTextField": .framework,
        "MyKSuite": .framework,
        "NukeUI": .framework,
        "Nuke": .framework,
        "RealmSwift": .framework,
        "Realm": .framework,
        "Sentry-Dynamic": .framework,
        "SwiftRegex": .framework,
        "VersionChecker": .framework,
        "_LottieStub": .framework
    ]
)
#endif

let package = Package(
    name: "Dependencies",
    dependencies: [
        .package(url: "https://github.com/airbnb/HorizonCalendar", .upToNextMajor(from: "2.0.0")),
        .package(url: "https://github.com/airbnb/lottie-spm", .upToNextMinor(from: "4.6.1")),
        .package(url: "https://github.com/Alamofire/Alamofire", .upToNextMajor(from: "5.2.2")),
        .package(url: "https://github.com/apple/swift-algorithms", .upToNextMajor(from: "1.2.0")),
        .package(url: "https://github.com/appstefan/HighlightSwift", .upToNextMajor(from: "1.1.0")),
        .package(url: "https://github.com/Infomaniak/MarkdownKit", branch: "master"),
        .package(url: "https://github.com/Cocoanetics/Kvitto", .upToNextMajor(from: "1.0.0")),
        .package(url: "https://github.com/flowbe/MaterialOutlinedTextField", .upToNextMajor(from: "0.1.0")),
        .package(url: "https://github.com/flowbe/SwiftRegex", .upToNextMajor(from: "1.0.0")),
        .package(url: "https://github.com/getsentry/sentry-cocoa", .upToNextMajor(from: "9.8.0")),
        .package(url: "https://github.com/Infomaniak/ios-bug-tracker", .upToNextMajor(from: "23.0.0")),
        .package(url: "https://github.com/Infomaniak/ios-core", .upToNextMajor(from: "22.0.0")),
        .package(url: "https://github.com/Infomaniak/ios-core-ui", branch: "copilot/shared-logout-alert"),
        .package(url: "https://github.com/Infomaniak/ios-core-uikit", .upToNextMajor(from: "6.0.0")),
        .package(url: "https://github.com/Infomaniak/ios-dependency-injection", .upToNextMajor(from: "2.0.5")),
        .package(url: "https://github.com/Infomaniak/ios-device-check", .upToNextMajor(from: "1.1.1")),
        .package(url: "https://github.com/Infomaniak/ios-features", .upToNextMajor(from: "14.0.0")),
        .package(url: "https://github.com/Infomaniak/ios-login", .upToNextMajor(from: "7.2.0")),
        .package(url: "https://github.com/Infomaniak/ios-notifications", .upToNextMajor(from: "19.0.0")),
        .package(url: "https://github.com/Infomaniak/ios-onboarding", .upToNextMajor(from: "1.5.0")),
        .package(url: "https://github.com/Infomaniak/ios-version-checker", .upToNextMajor(from: "22.0.0")),
        .package(url: "https://github.com/Infomaniak/LocalizeKit", .upToNextMajor(from: "1.0.2")),
        .package(url: "https://github.com/Infomaniak/swift-concurrency", .upToNextMajor(from: "1.0.0")),
        .package(url: "https://github.com/Infomaniak/swift-foundation", .upToNextMajor(from: "1.0.0")),
        .package(url: "https://github.com/matomo-org/matomo-sdk-ios", .upToNextMajor(from: "7.5.1")),
        .package(url: "https://github.com/ProxymanApp/atlantis", .upToNextMajor(from: "2.0.0")),
        .package(url: "https://github.com/ra1028/DifferenceKit", .upToNextMajor(from: "1.3.0")),
        .package(url: "https://github.com/realm/realm-swift", .upToNextMajor(from: "20.0.4")),
        .package(url: "https://github.com/emqx/swift-mqtt", .upToNextMajor(from: "1.5.0")),
        .package(url: "https://github.com/FelixHerrmann/swift-package-list", .upToNextMajor(from: "5.0.0"))
    ]
)
