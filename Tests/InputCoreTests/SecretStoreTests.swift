import XCTest
@testable import InputCore

final class SecretStoreTests: XCTestCase {
    func testSetSecretRoundTripAndDeletion() {
        let store = InMemorySecretStore()

        XCTAssertTrue(store.setSecret("sk-test", forAccount: "api-key"))
        XCTAssertEqual(store.secret(forAccount: "api-key"), "sk-test")

        XCTAssertTrue(store.setSecret(nil, forAccount: "api-key"))
        XCTAssertNil(store.secret(forAccount: "api-key"))
    }

    func testSeededValueIsReadableAndEmptyStringDeletes() {
        let store = InMemorySecretStore(["seeded": "value"])

        XCTAssertEqual(store.secret(forAccount: "seeded"), "value")
        XCTAssertTrue(store.setSecret("", forAccount: "seeded"))
        XCTAssertNil(store.secret(forAccount: "seeded"))
    }

    func testCopiesShareStorage() {
        let store = InMemorySecretStore()
        let copy = store

        XCTAssertTrue(store.setSecret("shared", forAccount: "account"))
        XCTAssertEqual(copy.secret(forAccount: "account"), "shared")
    }
}
