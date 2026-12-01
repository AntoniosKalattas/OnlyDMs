import XCTest
@testable import DMsOnly

final class URLRulesTests: XCTestCase {
    typealias V = InstagramDMView

    func testInstagramHost() {
        XCTAssertTrue(V.isInstagramHost("instagram.com"))
        XCTAssertTrue(V.isInstagramHost("www.Instagram.com"))
        XCTAssertTrue(V.isInstagramHost("i.instagram.com"))
        XCTAssertFalse(V.isInstagramHost("notinstagram.com"))
        XCTAssertFalse(V.isInstagramHost("instagram.com.evil.io"))
        XCTAssertFalse(V.isInstagramHost(nil))
    }

    func testLoginHelperHost() {
        XCTAssertTrue(V.isLoginHelperHost("www.facebook.com"))
        XCTAssertTrue(V.isLoginHelperHost("m.facebook.com"))
        XCTAssertTrue(V.isLoginHelperHost("accountscenter.meta.com"))
        XCTAssertFalse(V.isLoginHelperHost("fakefacebook.com"))
        XCTAssertFalse(V.isLoginHelperHost(nil))
    }

    func testAllowedPaths() {
        let allowed = ["/direct/inbox/", "/direct/t/123/", "/accounts/login/",
                       "/challenge/abc", "/two_factor", "/api/v1/x", "/direct"]
        for p in allowed {
            XCTAssertTrue(V.isAllowedInstagramURL(URL(string: "https://www.instagram.com\(p)")!), p)
        }
    }

    func testBlockedPaths() {
        let blocked = ["/", "/reels/", "/reel/abc/", "/explore/", "/someuser/",
                       "/p/abc/", "/stories/x/", "/directory", "/apix"]
        for p in blocked {
            XCTAssertFalse(V.isAllowedInstagramURL(URL(string: "https://www.instagram.com\(p)")!), p)
        }
    }

    func testInboxURL() {
        XCTAssertTrue(V.isInstagramHost(V.inboxURL.host))
        XCTAssertTrue(V.isAllowedInstagramURL(V.inboxURL))
    }
}
