// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PetTimer",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "PetTimer",
            path: "Sources/PetTimer"
        )
    ]
)
