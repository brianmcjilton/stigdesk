// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "STIGFormats", platforms: [.macOS(.v14)],
  products: [.library(name: "STIGFormats", targets: ["STIGFormats"])],
  targets: [
    .systemLibrary(name: "CArchive", path: "CArchive"),
    .target(name: "STIGFormats", dependencies: ["CArchive"], path: "macstig/Formats"),
    .testTarget(
      name: "FormatTests", dependencies: ["STIGFormats"], path: "Tests", exclude: ["Data"]),
  ])
