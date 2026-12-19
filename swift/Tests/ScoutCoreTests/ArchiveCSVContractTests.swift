import Foundation
import XCTest
@testable import ScoutCore

final class ArchiveCSVContractTests: XCTestCase {
    private let header = "\u{FEFF}Title,Company,Job category,Employment type,Work arrangement,Location,Eligibility,Pay,Hourly pay,Posted,Closing date,Source,Application URL,Original URL,Summary,First seen,Last retrieved,Eligible states,Education,Experience,Benefits,Skills\r\n"

    func testEmptyCSVKeepsDocumentedColumnsAndUTF8Marker() {
        XCTAssertEqual(String(decoding: SearchResultExport.csv([]), as: UTF8.self), header)
        XCTAssertEqual(header.split(separator: ",").count, 22)
    }

    func testCSVKeepsOldColumnOrderAndEscapesNewMetadata() throws {
        let date = ISO8601DateFormatter()
        var job = Job(id: "csv-fixture", title: "  =2+2", company: "Example, Inc.")
        job.category = "Customer support"
        job.jobType = "Full time"
        job.location = "Atlanta"
        job.workMode = .hybrid
        job.scope = "US"
        job.pay = "$24/hr"
        job.payHourly = 24
        job.posted = try XCTUnwrap(date.date(from: "2026-12-01T15:00:00Z"))
        job.closes = try XCTUnwrap(date.date(from: "2026-12-30T22:00:00Z"))
        job.source = "Example board"
        job.followUrl = "https://work.example.com/apply"
        job.url = "https://work.example.com/listing"
        job.summary = "Quoted \"label\"\nNext line"
        job.firstSeen = try XCTUnwrap(date.date(from: "2026-12-08T05:00:00Z"))
        job.lastRetrieved = try XCTUnwrap(date.date(from: "2026-12-18T03:45:00Z"))
        job.eligibleStateCodes = ["GA", "NC"]
        job.degree = "High school"
        job.reqs.experience = ["One year", "Email and chat"]
        job.reqs.benefits = ["\t@benefit", "Health insurance"]
        job.skills = ["Spreadsheet, basics", "Résumés"]

        let legacy: [String] = [
            "\"'  =2+2\"", "\"Example, Inc.\"", "\"Customer support\"", "\"Full time\"",
            "\"Hybrid\"", "\"Atlanta\"", "\"US\"", "\"$24/hr\"", "\"24.0\"",
            "\"2026-12-01T15:00:00Z\"", "\"2026-12-30T22:00:00Z\"", "\"Example board\"", "\"https://work.example.com/apply\"",
            "\"https://work.example.com/listing\"", "\"Quoted \"\"label\"\"\nNext line\""
        ]
        let appended: [String] = [
            "\"2026-12-08T05:00:00Z\"", "\"2026-12-18T03:45:00Z\"", "\"GA; NC\"", "\"High school\"",
            "\"One year; Email and chat\"", "\"'\t@benefit; Health insurance\"", "\"Spreadsheet, basics; Résumés\""
        ]
        XCTAssertEqual(legacy.count + appended.count, 22)
        let row = (legacy + appended).joined(separator: ",") + "\r\n"
        XCTAssertEqual(String(decoding: SearchResultExport.csv([job]), as: UTF8.self), header + row)
    }

    func testSparseJobKeepsBlankFieldsAndUsesOriginalApplicationURL() {
        var job = Job(id: "sparse-archive", title: "Support specialist", company: "Example")
        job.url = "https://example.com/jobs/1"

        let csv = String(decoding: SearchResultExport.csv([job]), as: UTF8.self)
        XCTAssertTrue(csv.hasPrefix(header))
        let rows = String(csv.dropFirst(header.count)).components(separatedBy: "\r\n")
        XCTAssertEqual(rows.count, 2)
        guard let row = rows.first else { return XCTFail("Expected one row") }
        let columns = row.components(separatedBy: ",")
        XCTAssertEqual(columns.count, 22)
        guard columns.count == 22 else { return }
        XCTAssertEqual(columns[0], "\"Support specialist\"")
        XCTAssertEqual(columns[12], "\"https://example.com/jobs/1\"")
        XCTAssertEqual(columns[13], columns[12])
        for index in [8, 9, 10, 15, 16, 17, 18, 19, 20, 21] {
            XCTAssertEqual(columns[index], "\"\"", "Unexpected metadata in column \(index)")
        }
        XCTAssertEqual(rows.last, "")
    }

    func testCSVNeutralizesLeadingSpreadsheetOperatorsButKeepsOrdinaryText() {
        let cases = [
            ("+1+2", "'+1+2"),
            (" -1+2", "' -1+2"),
            ("@total", "'@total"),
            ("\tSupport", "'\tSupport"),
            ("Support + billing", "Support + billing"),
            ("2026 hiring", "2026 hiring")
        ]

        for (title, expected) in cases {
            let job = Job(id: "spreadsheet-fixture", title: title, company: "Example")
            let csv = String(decoding: SearchResultExport.csv([job]), as: UTF8.self)
            XCTAssertTrue(csv.hasPrefix(header + "\"\(expected)\","), "Unexpected result for \(title.debugDescription)")
        }
    }

    func testMultipleRowsPreserveExportOrderAndOnlyOneHeader() {
        let jobs = [
            Job(id: "saved-order-first", title: "Zebra Support", company: "Example"),
            Job(id: "saved-order-second", title: "Accounting Assistant", company: "Example")
        ]

        let csv = String(decoding: SearchResultExport.csv(jobs), as: UTF8.self)
        let lines = csv.components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 4, "Unquoted line breaks should separate header, two records and the terminator")
        guard lines.count == 4 else { return }
        XCTAssertEqual(lines[0] + "\r\n", header)
        XCTAssertTrue(lines[1].hasPrefix("\"Zebra Support\","))
        XCTAssertTrue(lines[2].hasPrefix("\"Accounting Assistant\","))
        XCTAssertEqual(lines[3], "")
        XCTAssertEqual(csv.filter { $0 == "\u{FEFF}" }.count, 1, "Only the file begins with a UTF-8 marker")
    }

    func testTextExportUsesTheSameDirectLinkAndRetainsListingOrder() {
        var first = Job(id: "first", title: "Claims Support", company: "Example")
        first.workMode = .hybrid
        first.location = "Atlanta"
        first.pay = "$24/hr"
        first.url = "https://example.com/listing"
        first.followUrl = "https://example.com/careers/apply"
        var second = Job(id: "second", title: "Member Support", company: "Other")
        second.url = "https://other.example/jobs"
        let text = String(decoding: SearchResultExport.text([first, second]), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("JobPerch — 2 results\n\n1. Claims Support\nExample\nHybrid · Atlanta · $24/hr\n"))
        XCTAssertTrue(text.contains("https://example.com/careers/apply\n\n2. Member Support"))
        XCTAssertFalse(text.contains("https://example.com/listing"))
        XCTAssertTrue(text.hasSuffix("\nhttps://other.example/jobs"))
    }

    func testJSONExportRoundTripsArchiveMetadataAndOrder() throws {
        var first = Job(id: "claim", title: "Claims Support", company: "Example")
        first.firstSeen = Date(timeIntervalSince1970: 1_766_000_000)
        first.lastRetrieved = Date(timeIntervalSince1970: 1_766_001_000)
        first.eligibleStateCodes = ["GA", "NC"]
        first.followUrl = "https://example.com/careers/apply"
        let second = Job(id: "billing", title: "Billing", company: "Other")
        let data = try SearchResultExport.json([first, second])
        let decoded = try JSONDecoder().decode([Job].self, from: data)
        XCTAssertEqual(decoded.map(\.id), [first.id, second.id])
        XCTAssertEqual(decoded.first?.firstSeen, first.firstSeen)
        XCTAssertEqual(decoded.first?.lastRetrieved, first.lastRetrieved)
        XCTAssertEqual(decoded.first?.eligibleStateCodes, first.eligibleStateCodes)
        XCTAssertEqual(decoded.first?.applyURL, first.applyURL)
        XCTAssertNil(decoded.last?.firstSeen)
    }
}
