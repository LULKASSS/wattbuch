// swift-tools-version: 6.2
/* Logik von Wattbuch für iPhone, Apple TV und Mac. WattbuchKern: reine Rechnung ohne Fenster, ohne Bluetooth, ohne
   Dateien (Gegenstück zu src/kern/ und dem Takt aus src/maschine/). WattbuchFunk: Bluetooth über CoreBluetooth.
   Tests: swift test (läuft auf dem Mac, ohne Simulator). */
import PackageDescription

let package = Package(
  name: "WattbuchKern",
  platforms: [.iOS(.v26), .tvOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "WattbuchKern", targets: ["WattbuchKern"]),
    .library(name: "WattbuchFunk", targets: ["WattbuchFunk"]),
  ],
  targets: [
    .target(name: "WattbuchKern"),
    .target(name: "WattbuchFunk", dependencies: ["WattbuchKern"]),
    .testTarget(name: "WattbuchKernTests", dependencies: ["WattbuchKern", "WattbuchFunk"], resources: [.copy("Vorgaben")]),
  ],
  swiftLanguageModes: [.v6]
)
