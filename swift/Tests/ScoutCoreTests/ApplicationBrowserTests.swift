import XCTest
@testable import ScoutCore

final class ApplicationBrowserTests: XCTestCase {
    func testBrowserFailureHandoffKeepsKnownDestinationAndHidesPrivateParts() throws {
        let address = try XCTUnwrap(URL(string: "https://ATS.example.org/apply?token=private-value"))
        let handoff = try XCTUnwrap(browserFailureHandoff(knownAddress: address, privateSession: false))
        XCTAssertEqual(handoff.address, address)
        XCTAssertEqual(handoff.host, "ats.example.org")
        XCTAssertTrue(handoff.explanation.contains("its own existing session"))
        XCTAssertTrue(handoff.explanation.contains("link itself may contain private information"))
        XCTAssertFalse(handoff.explanation.contains("private-value"))
        XCTAssertNil(browserFailureHandoff(knownAddress: address, privateSession: true))
        for value in ["https://ats.example.org/apply#private", "https://ats.example.org/signin"] {
            XCTAssertNil(browserFailureHandoff(knownAddress: try XCTUnwrap(URL(string: value)), privateSession: true))
        }
        let clean = try XCTUnwrap(URL(string: "https://ats.example.org/jobs"))
        XCTAssertEqual(browserFailureHandoff(knownAddress: clean, privateSession: true)?.address, clean)
        XCTAssertNil(browserFailureHandoff(knownAddress: nil, privateSession: false))
        for value in ["http://jobs.example.org", "https://jobs.internal", "https://name:secret@jobs.example.org"] {
            XCTAssertNil(browserFailureHandoff(knownAddress: try XCTUnwrap(URL(string: value)), privateSession: false))
        }
    }

    func testSiteTrailIsBoundedAndDiscardsPrivateURLPartsAndDuplicateHops() throws {
        let employer = try XCTUnwrap(URL(string: "https://JOBS.example.org./apply?token=secret"))
        let employerNext = try XCTUnwrap(URL(string: "https://jobs.example.org/another"))
        let hiring = try XCTUnwrap(URL(string: "https://hire.example.com/account#password"))
        let local = try XCTUnwrap(URL(string: "https://jobs.internal/"))
        var trail = updatedBrowserSiteTrail([], committedAddress: employer, limit: 2)
        XCTAssertEqual(trail, ["jobs.example.org"])
        trail = updatedBrowserSiteTrail(trail, committedAddress: employerNext, limit: 2)
        XCTAssertEqual(trail, ["jobs.example.org"])
        trail = updatedBrowserSiteTrail(trail, committedAddress: hiring, limit: 2)
        XCTAssertEqual(trail, ["jobs.example.org", "hire.example.com"])
        XCTAssertEqual(updatedBrowserSiteTrail(trail, committedAddress: local, limit: 2), trail)
        XCTAssertEqual(updatedBrowserSiteTrail(trail, committedAddress: employer, limit: 2),
                       ["hire.example.com", "jobs.example.org"])
        XCTAssertEqual(updatedBrowserSiteTrail(trail, committedAddress: employer, limit: 8),
                       ["hire.example.com", "jobs.example.org"])
        XCTAssertEqual(updatedBrowserSiteTrail(trail, committedAddress: employer, limit: 0), [])
    }

    func testPrivateCompanionUsesOnlyOriginalSupportedAddressAndDoesNotNest() throws {
        let original = try XCTUnwrap(URL(string: "https://jobs.example.org/application?id=42"))
        let insecure = try XCTUnwrap(URL(string: "http://jobs.example.org/application"))
        let local = try XCTUnwrap(URL(string: "https://jobs.internal/application"))
        let userInfo = try XCTUnwrap(URL(string: "https://applicant:secret@jobs.example.org/application"))
        XCTAssertEqual(privateApplicationCompanionAddress(original: original, alreadyPrivate: false), original)
        XCTAssertNil(privateApplicationCompanionAddress(original: original, alreadyPrivate: true))
        for url in [insecure, local, userInfo] {
            XCTAssertNil(privateApplicationCompanionAddress(original: url, alreadyPrivate: false))
        }
    }

    func testBrowserSiteIdentityShowsHostsWithoutPrivateURLComponents() throws {
        let original = try XCTUnwrap(URL(string: "https://JOBS.example.org./private-path?token=hidden"))
        let normal = try XCTUnwrap(URL(string: "https://jobs.example.org/other"))
        let redirected = try XCTUnwrap(URL(string: "https://xn--bcher-kva.example.org/apply#private"))
        let insecure = try XCTUnwrap(URL(string: "http://jobs.example.org/hidden"))
        let same = browserSiteIdentity(original: original, current: normal)
        XCTAssertEqual(same.originalHost, "jobs.example.org")
        XCTAssertEqual(same.currentHost, "jobs.example.org")
        XCTAssertFalse(same.hostChanged)
        XCTAssertFalse(same.usesInternationalDomain)
        let changed = browserSiteIdentity(original: original, current: redirected)
        XCTAssertEqual(changed.currentHost, "xn--bcher-kva.example.org")
        XCTAssertTrue(changed.hostChanged)
        XCTAssertTrue(changed.usesInternationalDomain)
        XCTAssertNil(browserSiteIdentity(original: original, current: insecure).currentHost)
    }

    func testSeparatePageOnlyAllowsSafeGET() throws {
        let link = try XCTUnwrap(URL(string: "https://example.com/benefits"))
        XCTAssertTrue(browserSeparateGETAllowed(url: link, method: "GET", hasBody: false))
        XCTAssertFalse(browserSeparateGETAllowed(url: link, method: "POST", hasBody: true))
        XCTAssertFalse(browserSeparateGETAllowed(url: link, method: "GET", hasBody: true))
        XCTAssertFalse(browserSeparateGETAllowed(url: link, method: nil, hasBody: false))
        let unsafe = try XCTUnwrap(URL(string: "http://example.com/"))
        XCTAssertFalse(browserSeparateGETAllowed(url: unsafe, method: "GET", hasBody: false))
    }

    func testScriptPopupPermissionIsHostScoped() throws {
        let current = try XCTUnwrap(URL(string: "https://careers.example.com/jobs"))
        let host = applicationBrowserPopupPermissionHost(current)
        XCTAssertTrue(browserScriptPopupPermissionAllowed(authorizedHost: host, scheme: "https", host: "careers.example.com", port: 443, current: current))
        XCTAssertFalse(browserScriptPopupPermissionAllowed(authorizedHost: host, scheme: "https", host: "login.example.com", port: 443, current: current))
        XCTAssertFalse(browserScriptPopupPermissionAllowed(authorizedHost: host, scheme: "http", host: "careers.example.com", port: 80, current: current))
        XCTAssertFalse(browserScriptPopupPermissionAllowed(authorizedHost: nil, scheme: "https", host: "careers.example.com", port: 443, current: current))
        let other = try XCTUnwrap(URL(string: "https://other.example.com/"))
        XCTAssertFalse(browserScriptPopupPermissionAllowed(authorizedHost: host, scheme: "https", host: "careers.example.com", port: 443, current: other))
    }

    func testEmailLinks() throws {
        XCTAssertEqual(browserMailRecipient(try XCTUnwrap(URL(string: "mailto:jobs@example.com?subject=Application"))), "jobs@example.com")
        for link in ["mailto:jobs@example.com?bcc=other@example.com", "mailto:jobs@example.com,other@example.com",
                     "mailto:jobs@example.com?subject=hello%0D%0ABcc:other@example.com",
                     "mailto:jobs@localhost", "https://example.com"] {
            XCTAssertNil(browserMailRecipient(try XCTUnwrap(URL(string: link))), link)
        }
    }

    func testFileUploadOrigins() {
        XCTAssertEqual(browserUploadOriginHost(scheme: "https", host: "uploads.example.com", port: 443), "uploads.example.com")
        XCTAssertEqual(browserUploadOriginHost(scheme: "https", host: "example.com", port: 0), "example.com")
        XCTAssertNil(browserUploadOriginHost(scheme: "http", host: "example.com", port: 80))
        XCTAssertNil(browserUploadOriginHost(scheme: "https", host: "localhost", port: 443))
        XCTAssertNil(browserUploadOriginHost(scheme: "https", host: "example.com", port: 8443))
        XCTAssertNil(browserUploadOriginHost(scheme: "null", host: "", port: 0))
    }

    func testRecoveryAddress() throws {
        let current = try XCTUnwrap(URL(string: "https://example.com/current"))
        let requested = try XCTUnwrap(URL(string: "https://example.com/request"))
        let reported = try XCTUnwrap(URL(string: "https://example.com/redirect"))
        let unsafe = try XCTUnwrap(URL(string: "http://example.com/"))
        XCTAssertEqual(browserRecoveryAddress(reported: reported, requested: requested, current: current), reported)
        XCTAssertEqual(browserRecoveryAddress(reported: unsafe, requested: requested, current: current), requested)
        XCTAssertEqual(browserRecoveryAddress(reported: nil, requested: nil, current: current), current)
        XCTAssertNil(browserRecoveryAddress(reported: unsafe, requested: nil, current: unsafe))
    }

    func testNavigationProtectionPreferences() throws {
        var settings = Settings()
        XCTAssertTrue(settings.browserConfirmReload)
        XCTAssertFalse(settings.browserConfirmClose)
        settings.browserConfirmReload = false
        settings.browserConfirmClose = true
        let restored = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(restored.browserConfirmReload)
        XCTAssertTrue(restored.browserConfirmClose)
    }

    func testDefaultsAndMigration() throws {
        XCTAssertEqual(Settings().openLinksWith, "safari")
        XCTAssertTrue(Settings().useApplicationBrowser)
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"openLinksWith":"default"}"#.utf8))
        XCTAssertEqual(old.openLinksWith, "safari")
        XCTAssertTrue(old.useApplicationBrowser)
        let chrome = try JSONDecoder().decode(Settings.self, from: Data(#"{"openLinksWith":"chrome"}"#.utf8))
        XCTAssertEqual(chrome.openLinksWith, "chrome")
        XCTAssertFalse(chrome.useApplicationBrowser)
        let legacy = try JSONDecoder().decode(Settings.self, from: Data(#"{"openLinksWith":"safari","useApplicationBrowser":false,"v240":true}"#.utf8))
        XCTAssertTrue(legacy.useApplicationBrowser)
    }

    func testExplicitChoicePersists() throws {
        var settings = Settings()
        settings.openLinksWith = "default"
        settings.useApplicationBrowser = false
        let decoded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.openLinksWith, "default")
        XCTAssertFalse(decoded.useApplicationBrowser)
    }

    func testSafeDownloadNames() {
        XCTAssertEqual(safeApplicationDownloadName("application.pdf"), "application.pdf")
        XCTAssertEqual(safeApplicationDownloadName("../resume.pdf"), "_resume.pdf")
        XCTAssertEqual(safeApplicationDownloadName("..."), "download")
        XCTAssertFalse(safeApplicationDownloadName("folder\\file.txt").contains("\\"))
        XCTAssertLessThanOrEqual(safeApplicationDownloadName(String(repeating: "a", count: 200)).count, 180)
        let unicodeName = safeApplicationDownloadName(String(repeating: "文", count: 200) + ".pdf")
        XCTAssertLessThanOrEqual(unicodeName.utf8.count, 180)
        XCTAssertTrue(unicodeName.hasSuffix(".pdf"))
    }

    func testAddressEntryAndHostChanges() throws {
        XCTAssertEqual(parsedApplicationBrowserAddress(" careers.example.com/jobs ")?.absoluteString,
                       "https://careers.example.com/jobs")
        for entry in ["http://example.com", "javascript:alert(1)", "file:///tmp/a",
                      "example.com\\other", "example.com/a b", "example.com@other.com",
                      "example..com", "example.0x7f000001", "example.local"] {
            XCTAssertNil(parsedApplicationBrowserAddress(entry), entry)
        }
        let original = try XCTUnwrap(URL(string: "https://careers.example.com/jobs"))
        let same = try XCTUnwrap(URL(string: "https://CAREERS.example.com/other"))
        let other = try XCTUnwrap(URL(string: "https://login.example.com/"))
        XCTAssertFalse(applicationBrowserHostChanged(from: original, to: same))
        XCTAssertTrue(applicationBrowserHostChanged(from: original, to: other))
        XCTAssertTrue(applicationBrowserHasInternationalHost(try XCTUnwrap(URL(string: "https://xn--bcher-kva.example.com/"))))
    }

    func testPopupPolicy() throws {
        let url = try XCTUnwrap(URL(string: "https://login.example.com/"))
        XCTAssertTrue(applicationBrowserPopupAllowed(url, userAction: true, allowScripts: false))
        XCTAssertFalse(applicationBrowserPopupAllowed(url, userAction: false, allowScripts: false))
        XCTAssertTrue(applicationBrowserPopupAllowed(url, userAction: false, allowScripts: true))
        let blank = try XCTUnwrap(URL(string: "about:blank"))
        XCTAssertTrue(applicationBrowserPopupAllowed(blank, userAction: false, allowScripts: true))
        XCTAssertFalse(applicationBrowserPopupAllowed(blank, userAction: true, allowScripts: false))
        XCTAssertFalse(applicationBrowserURLAllowed(blank))
        for address in ["about:blank#other", "about:srcdoc", "data:text/html,test", "http://example.com", "https://localhost/"] {
            XCTAssertFalse(applicationBrowserPopupAllowed(try XCTUnwrap(URL(string: address)), userAction: true, allowScripts: true))
        }
    }

    func testNavigationRestrictions() throws {
        for link in ["https://careers.example.com/job", "https://login.example.org:443/"] {
            XCTAssertTrue(applicationBrowserURLAllowed(try XCTUnwrap(URL(string: link))))
        }
        for link in ["http://example.org", "file:///tmp/a", "https://example.org@evil.org",
                     "https://localhost/", "https://127.0.0.1/", "https://[::1]/",
                     "https://careers.internal/", "https://example.org:8443/"] {
            XCTAssertFalse(applicationBrowserURLAllowed(try XCTUnwrap(URL(string: link))), link)
        }
    }
}
