import XCTest
import CalcCore
@testable import Arithen

@MainActor
final class CloudConsentTests: XCTestCase {
    private var credentials: CloudCredentials!
    private var cloud: CloudBackupModel!
    private var vault: VaultModel!
    private let library = UUID()

    override func setUpWithError() throws {
        credentials = CloudCredentials(service: "studio.n3mo.calc84.consent-tests." + UUID().uuidString)
        cloud = CloudBackupModel(credentials: credentials)
        vault = VaultModel()
        vault.unlocked = true
        cloud.setLibrary(library)
    }

    override func tearDownWithError() throws {
        cloud.lock()
        for provider in CloudProvider.allCases { try credentials.remove(provider) }
    }

    private func signIn(_ provider: CloudProvider, _ address: String) throws {
        try credentials.save(CloudLogin(email: address, secret: "fixture"), for: provider)
        cloud.refresh()
    }

    func testChangingAccountsBlocksAllUploadPathsWithoutChangingExclusions() throws {
        for provider in CloudProvider.backupProviders {
            try signIn(provider, "one@example.invalid")
            let first = try XCTUnwrap(cloud.destinationForReview(provider))
            cloud.approve(first, vault: vault)
            XCTAssertTrue(cloud.backupConnections.contains(provider))
            let policy = CloudBackupPolicy(mode: .automatic, selected: [UUID()], blocked: [UUID()])
            vault.cloudPreferences[provider] = policy
            cloud.disconnect(provider)
            try signIn(provider, "two@example.invalid")
            XCTAssertTrue(cloud.connected.contains(provider))
            XCTAssertFalse(cloud.backupConnections.contains(provider))
            cloud.backup(vault: vault, automaticOnly: true)
            XCTAssertFalse(cloud.running)
            cloud.backup(vault: vault, only: provider, verifyAll: true)
            XCTAssertFalse(cloud.running)
            cloud.backup(vault: vault)
            XCTAssertFalse(cloud.running)
            XCTAssertEqual(vault.cloudPreferences[provider], policy)
            XCTAssertThrowsError(try credentials.approve(first))
            let second = try XCTUnwrap(cloud.destinationForReview(provider))
            XCTAssertEqual(second.email, "two@example.invalid")
            XCTAssertNotEqual(first.connectionID, second.connectionID)
            XCTAssertFalse(vault.busy)
            cloud.disconnect(provider)
        }
    }

    func testApprovalSurvivesRelaunchButIsLimitedToOneLibraryAndProvider() throws {
        try signIn(.mega, "one@example.invalid")
        try signIn(.koofr, "one@example.invalid")
        let target = try XCTUnwrap(cloud.destinationForReview(.mega))
        cloud.approve(target, vault: vault)
        let next = CloudBackupModel(credentials: credentials)
        next.setLibrary(library)
        XCTAssertEqual(next.backupConnections, [.mega])
        next.lock()
        XCTAssertTrue(next.backupConnections.isEmpty)
        next.setLibrary(UUID())
        XCTAssertTrue(next.backupConnections.isEmpty)
        next.approve(target, vault: vault)
        XCTAssertTrue(next.backupConnections.isEmpty)
        XCTAssertEqual(next.connected, [.mega, .koofr])
    }

    func testStaleDialogCannotApproveAnotherSessionEvenForSameEmail() throws {
        try signIn(.mega, "one@example.invalid")
        let target = try XCTUnwrap(cloud.destinationForReview(.mega))
        try signIn(.mega, target.email)
        cloud.approve(target, vault: vault)
        XCTAssertTrue(cloud.backupConnections.isEmpty)
        let current = try XCTUnwrap(cloud.destinationForReview(.mega))
        vault.unlocked = false
        cloud.approve(current, vault: vault)
        XCTAssertTrue(cloud.backupConnections.isEmpty)
    }

    func testOldSignInIsReadOnlyUntilConfirmedAndBlompStaysReadOnly() throws {
        let data = Data(#"{"email":"old@example.invalid","secret":"fixture"}"#.utf8)
        let old = try JSONDecoder().decode(CloudLogin.self, from: data)
        XCTAssertNil(old.connectionID)
        try credentials.save(old, for: .koofr)
        try credentials.save(old, for: .blomp)
        cloud.refresh()
        XCTAssertEqual(cloud.connected, [.koofr, .blomp])
        XCTAssertTrue(cloud.backupConnections.isEmpty)
        let target = try XCTUnwrap(cloud.destinationForReview(.koofr))
        cloud.approve(target, vault: vault)
        XCTAssertEqual(cloud.backupConnections, [.koofr])
        XCTAssertNil(cloud.destinationForReview(.blomp))
        XCTAssertThrowsError(try credentials.approve(.init(provider: .blomp, email: old.email,
                                                         connectionID: nil, libraryID: library)))
    }
}
