import XCTest
import Security
import CalcCore
@testable import Arithen

@MainActor
final class DeviceAccessTests: XCTestCase {
    private var service: String!
    private var root: URL!
    private var access: DeviceAccess!
    private let personalCode = "234567"

    override func setUpWithError() throws {
        service = "studio.n3mo.calc84.access-tests." + UUID().uuidString
        access = DeviceAccess(service: service)
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        SecItemDelete(query as CFDictionary)
        try FileManager.default.removeItem(at: root)
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service!,
         kSecAttrAccount as String: "local-library", kSecAttrSynchronizable as String: false]
    }

    private func credential(id: UUID = UUID(), byte: UInt8 = 7) throws -> VaultCredential {
        let data = try JSONSerialization.data(withJSONObject: ["id": id.uuidString,
            "key": Data(repeating: byte, count: 32).base64EncodedString()])
        return try JSONDecoder().decode(VaultCredential.self, from: data)
    }

    func testLegacyRecordDoesNotSilentlyEnableStarterCode() async throws {
        struct LegacyRecord: Encodable {
            let credential: VaultCredential
            let salt: Data
            let verifier: Data
            let failures = 0
            let nextAttempt = Date.distantPast
        }
        let key = try credential()
        let salt = VaultCode.salt()
        let record = LegacyRecord(credential: key, salt: salt, verifier: try VaultCode.verifier(personalCode, salt: salt))
        var request = query
        request[kSecValueData as String] = try JSONEncoder().encode(record)
        request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        XCTAssertEqual(SecItemAdd(request as CFDictionary, nil), errSecSuccess)

        let enabled = try await access.backupCodeEnabled(for: key.id)
        let starter = try await access.unlock(code: VaultCode.starter, id: key.id)
        let personal = try await access.unlock(code: personalCode, id: key.id)
        XCTAssertFalse(enabled)
        XCTAssertNil(starter)
        XCTAssertEqual(personal?.key, key.key)
    }

    func testChoicePersistsAcrossReloadAndPersonalCodeChange() async throws {
        let key = try credential()
        try await access.enroll(code: personalCode, credential: key, backupCodeEnabled: true)
        let reloaded = DeviceAccess(service: service)
        let starter = try await reloaded.unlock(code: VaultCode.starter, id: key.id)
        XCTAssertEqual(starter?.key, key.key)
        try await reloaded.change(old: personalCode, new: "345678", id: key.id)
        let retained = try await reloaded.backupCodeEnabled(for: key.id)
        let old = try await reloaded.unlock(code: personalCode, id: key.id)
        let new = try await reloaded.unlock(code: "345678", id: key.id)
        XCTAssertTrue(retained)
        XCTAssertNil(old)
        XCTAssertEqual(new?.key, key.key)

        try await reloaded.setBackupCodeEnabled(false, credential: key)
        let disabled = DeviceAccess(service: service)
        let flag = try await disabled.backupCodeEnabled(for: key.id)
        let rejectedStarter = try await disabled.unlock(code: VaultCode.starter, id: key.id)
        let retainedPersonal = try await disabled.unlock(code: "345678", id: key.id)
        XCTAssertFalse(flag)
        XCTAssertNil(rejectedStarter)
        XCTAssertEqual(retainedPersonal?.key, key.key)
    }

    func testCredentialMismatchCannotEnableBackupOrReplaceCode() async throws {
        let key = try credential()
        try await access.enroll(code: personalCode, credential: key)
        for wrong in [try credential(id: key.id, byte: 9), try credential()] {
            do {
                try await access.setBackupCodeEnabled(true, credential: wrong)
                XCTFail("A mismatched credential enabled backup access")
            } catch { }
            do {
                try await access.replaceCode(new: "345678", credential: wrong)
                XCTFail("A mismatched credential replaced the personal code")
            } catch { }
        }
        let enabled = try await access.backupCodeEnabled(for: key.id)
        let personal = try await access.unlock(code: personalCode, id: key.id)
        XCTAssertFalse(enabled)
        XCTAssertEqual(personal?.key, key.key)
    }

    func testBackupCodeRespectsExistingAttemptDelay() async throws {
        let key = try credential()
        try await access.enroll(code: personalCode, credential: key, backupCodeEnabled: true)
        for _ in 0..<5 { _ = try await access.unlock(code: "999999", id: key.id) }
        let throttled = try await access.unlock(code: VaultCode.starter, id: key.id)
        XCTAssertNil(throttled)
        do {
            _ = try await access.unlock(code: VaultCode.starter, id: key.id, reportThrottle: true)
            XCTFail("Backup code bypassed the installation's retry delay")
        } catch is DeviceAccess.RetryDelay { }
    }

    func testFailedPreferenceSaveDoesNotPublishEnabledState() async throws {
        let engine = VaultEngine(root: root.appendingPathComponent("library"))
        _ = try await engine.create(password: "disposable access persistence key")
        let key = try await engine.credential()
        try await access.enroll(code: personalCode, credential: key)
        await engine.lock()
        let model = VaultModel(engine: engine, deviceAccess: access)
        let entered = await model.enter(code: personalCode)
        XCTAssertTrue(entered)
        // Simulate secure access disappearing while the library remains open.
        try await access.forget(for: key.id)
        await model.setBackupCodeEnabled(true)
        XCTAssertFalse(model.backupCodeEnabled)
        XCTAssertNotNil(model.message)
        model.lock()
        await engine.lock()
    }

    func testStarterSessionCanResetForgottenCodeButLockRevokesAuthority() async throws {
        let engine = VaultEngine(root: root.appendingPathComponent("library"))
        _ = try await engine.create(password: "disposable access recovery key")
        let key = try await engine.credential()
        try await access.enroll(code: personalCode, credential: key, backupCodeEnabled: true)
        await engine.lock()
        let model = VaultModel(engine: engine, deviceAccess: access)

        let entered = await model.enter(code: VaultCode.starter)
        XCTAssertTrue(entered)
        XCTAssertTrue(model.unlocked)
        XCTAssertTrue(model.mayResetCalculatorCode)
        let replaced = await model.changeCode(old: "", new: "345678")
        XCTAssertTrue(replaced)
        XCTAssertFalse(model.mayResetCalculatorCode)
        XCTAssertTrue(model.backupCodeEnabled)
        let cannotReuseAuthority = await model.changeCode(old: "", new: "456789")
        XCTAssertFalse(cannotReuseAuthority)

        model.lock()
        XCTAssertFalse(model.mayResetCalculatorCode)
        let reentered = await model.enter(code: VaultCode.starter)
        XCTAssertTrue(reentered)
        XCTAssertTrue(model.mayResetCalculatorCode)
        model.lock()
        let cannotChangeLocked = await model.changeCode(old: "", new: "456789")
        XCTAssertFalse(cannotChangeLocked)
        let personalEntry = await model.enter(code: "345678")
        XCTAssertTrue(personalEntry)
        XCTAssertFalse(model.mayResetCalculatorCode)
        await model.setBackupCodeEnabled(false)
        XCTAssertFalse(model.backupCodeEnabled)
        model.lock()
        let recoveryEntry = await model.enter(code: VaultCode.starter)
        XCTAssertTrue(recoveryEntry, "Disabled starter code must still open recovery")
        XCTAssertFalse(model.unlocked, "Recovery entry must not unlock the library")
        XCTAssertFalse(model.mayResetCalculatorCode)
        await model.setBackupCodeEnabled(true)
        let stillDisabled = try await access.backupCodeEnabled(for: key.id)
        XCTAssertFalse(stillDisabled, "Locked settings must not change secure access")
        model.lock()
        await engine.lock()
    }
}
