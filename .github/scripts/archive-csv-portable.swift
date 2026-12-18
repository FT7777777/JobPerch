import Foundation

enum HarnessError: Error { case layoutChanged(String) }
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
let core = source.appendingPathComponent("swift/Sources/ScoutCore")
func read(_ file: String) throws -> String {
    try String(contentsOf: core.appendingPathComponent(file), encoding: .utf8)
}
func section(_ text: String, _ start: String, _ end: String) throws -> String {
    guard text.components(separatedBy: start).count == 2,
          text.components(separatedBy: end).count == 2,
          let first = text.range(of: start),
          let last = text.range(of: end, range: first.upperBound..<text.endIndex)
    else { throw HarnessError.layoutChanged(start) }
    return String(text[first.lowerBound..<last.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
}
let models = try read("Models.swift")
let mode = try section(models, "public enum WorkMode:", "/// Additional local refinements")
var job = try section(models, "public struct Job:", "public struct QuickLink:")
let identity = try section(job, "    public var workLocationKey:", "    public var scope =")
// Listing-identity logic alone depends on board network metadata; CSV only needs the model.
job = job.replacingOccurrences(of: identity, with: "")
let date = try section(models, "struct GoDate: Codable", #"/// "UnitedHealth Group / Optum""#)
let reqs = try section(try read("Requirements.swift"), "public struct JobReqs:", "private struct ReqRule")
let exporter = try section(try read("SearchResultExport.swift"), "public enum SearchResultExport", "public struct PerchResultControls")
let testDir = destination.appendingPathComponent("Tests/ScoutCoreTests")
let codeDir = destination.appendingPathComponent("Sources/ScoutCore")
let manager = FileManager.default
try manager.createDirectory(at: testDir, withIntermediateDirectories: true)
try manager.createDirectory(at: codeDir, withIntermediateDirectories: true)
try (["import Foundation", mode, job, date, reqs, exporter].joined(separator: "\n\n") + "\n")
    .write(to: codeDir.appendingPathComponent("PortableExports.swift"), atomically: true, encoding: .utf8)
let name = "ArchiveCSVContractTests.swift"
try manager.copyItem(at: URL(fileURLWithPath: "swift/Tests/ScoutCoreTests/" + name), to: testDir.appendingPathComponent(name))
try """
// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "ArchiveCSVCheck", targets: [
    .target(name: "ScoutCore"),
    .testTarget(name: "ScoutCoreTests", dependencies: ["ScoutCore"])
])
""".write(to: destination.appendingPathComponent("Package.swift"), atomically: true, encoding: .utf8)
