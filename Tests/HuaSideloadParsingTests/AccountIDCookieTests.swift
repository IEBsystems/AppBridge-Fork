import XCTest
@testable import HuaSideloadParsing

final class AccountIDCookieTests: XCTestCase {
    func testReadsTheAccountCookie() {
        XCTAssertEqual(AccountIDCookie.accountID(in: [("userId", ".cloud.huawei.com", "123456789012345")]), "123456789012345")
        XCTAssertEqual(AccountIDCookie.accountID(in: [("uid", ".vmall.com", "987654321")]), "987654321")
    }

    func testIgnoresOtherCookies() {
        XCTAssertNil(AccountIDCookie.accountID(in: [("uid", ".huawei.com", "123")]))            // uid only counts on vmall.com
        XCTAssertNil(AccountIDCookie.accountID(in: [("userId", "evilhuawei.com", "123")]))
        XCTAssertNil(AccountIDCookie.accountID(in: [("userId", ".huawei.com", "abc")]))
        XCTAssertNil(AccountIDCookie.accountID(in: [("userId", ".huawei.com", "0000")]))
        XCTAssertNil(AccountIDCookie.accountID(in: [("userId", ".huawei.com", "12345678901234567890")]))
    }

    func testConflictingValuesGiveNothing() {
        XCTAssertNil(AccountIDCookie.accountID(in: [("userId", ".huawei.com", "111"), ("uid", ".vmall.com", "222")]))
        XCTAssertEqual(AccountIDCookie.accountID(in: [("userId", ".huawei.com", "111"), ("uid", ".vmall.com", "111")]), "111")
    }
}
