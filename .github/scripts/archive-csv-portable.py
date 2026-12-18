"""Compile the production CSV formatter and data model without their UI call sites."""
from pathlib import Path
import sys

source, destination = map(Path, sys.argv[1:])
core = source / "swift/Sources/ScoutCore"
models = (core / "Models.swift").read_text(encoding="utf-8")
requirements = (core / "Requirements.swift").read_text(encoding="utf-8")
exports = (core / "SearchResultExport.swift").read_text(encoding="utf-8")

def section(text, start, end):
    if text.count(start) != 1 or text.count(end) != 1:
        raise ValueError(f"The pinned source layout changed at {start} or {end}")
    first = text.index(start)
    return text[first:text.index(end, first + len(start))].strip()

mode = section(models, "public enum WorkMode:", "/// Additional local refinements")
job = section(models, "public struct Job:", "public struct QuickLink:")
# The listing identity computed properties depend on network reader metadata,
# which is not linked or exercised by this CSV-focused build.
identity = section(job, "    public var workLocationKey:", "    public var scope =")
job = job.replace(identity, "", 1)
go_date = section(models, "struct GoDate: Codable", '/// "UnitedHealth Group / Optum"')
reqs = section(requirements, "public struct JobReqs:", "private struct ReqRule")
export = section(exports, "public enum SearchResultExport", "public struct PerchResultControls")
code = destination / "Sources/ScoutCore"
tests = destination / "Tests/ScoutCoreTests"
code.mkdir(parents=True, exist_ok=True)
tests.mkdir(parents=True, exist_ok=True)
(code / "PortableExports.swift").write_text("\n\n".join(["import Foundation", mode, job, go_date, reqs, export]) + "\n", encoding="utf-8")
original_test = Path("swift/Tests/ScoutCoreTests/ArchiveCSVContractTests.swift")
(tests / original_test.name).write_bytes(original_test.read_bytes())
(destination / "Package.swift").write_text("""// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "ArchiveCSVCheck", targets: [
    .target(name: "ScoutCore"),
    .testTarget(name: "ScoutCoreTests", dependencies: ["ScoutCore"])
])
""", encoding="utf-8")
