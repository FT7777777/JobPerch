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
        job.scope = "US"
        job.pay = "$24/hr"
        job.payHourly = 24
        job.posted = try XCTUnwrap(date.date(from: "2026-12-01T15:00:00Z"))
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
            "\"\(job.workMode.rawValue)\"", "\"Atlanta\"", "\"US\"", "\"$24/hr\"", "\"24.0\"",
            "\"2026-12-01T15:00:00Z\"", "\"\"", "\"Example board\"", "\"https://work.example.com/apply\"",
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
}
