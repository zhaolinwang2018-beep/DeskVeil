import Foundation
import CryptoKit
import DeskVeilShared

enum CredentialError: LocalizedError {
    case tooShort
    case missing
    case wrongPassword
    case storageFailure(String)
    case invalidRecord

    var errorDescription: String? {
        switch self {
        case .tooShort:
            return "应用密码至少需要 6 个字符。"
        case .missing:
            return "请先设置应用密码。"
        case .wrongPassword:
            return "密码不正确，请重新输入。"
        case .storageFailure(let detail):
            return "无法读写本地密码记录：\(detail)"
        case .invalidRecord:
            return "本地密码校验记录损坏，请使用系统验证重置。"
        }
    }
}

private struct StoredCredentialRecord: Codable {
    var version: Int
    var iterations: Int
    var saltBase64: String
    var hashBase64: String
    var updatedAt: Date
}

final class CredentialStore {
    private let fileURL: URL
    private let iterations = 120_000

    init() {
        self.fileURL = LiveStatusStorage.appSupportDirectory.appendingPathComponent("credential.json")
    }

    var hasPassword: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    func setPassword(_ password: String) throws {
        guard password.count >= 6 else {
            throw CredentialError.tooShort
        }
        var saltBytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, saltBytes.count, &saltBytes)
        guard status == errSecSuccess else {
            throw CredentialError.storageFailure("无法生成随机盐值")
        }
        let salt = Data(saltBytes)
        let derived = deriveKey(password: password, salt: salt, iterations: iterations)
        let record = StoredCredentialRecord(
            version: 1,
            iterations: iterations,
            saltBase64: salt.base64EncodedString(),
            hashBase64: derived.base64EncodedString(),
            updatedAt: Date()
        )
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(record)
            try data.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            throw CredentialError.storageFailure(error.localizedDescription)
        }
    }

    func changePassword(current: String, newPassword: String) throws {
        guard try verify(password: current) else {
            throw CredentialError.wrongPassword
        }
        try setPassword(newPassword)
    }

    func verify(password: String) throws -> Bool {
        guard hasPassword else {
            throw CredentialError.missing
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw CredentialError.storageFailure(error.localizedDescription)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let record = try? decoder.decode(StoredCredentialRecord.self, from: data),
              let salt = Data(base64Encoded: record.saltBase64),
              let expected = Data(base64Encoded: record.hashBase64) else {
            throw CredentialError.invalidRecord
        }
        let computed = deriveKey(password: password, salt: salt, iterations: max(record.iterations, 1))
        return constantTimeEqual(computed, expected)
    }

    private func deriveKey(password: String, salt: Data, iterations: Int) -> Data {
        let key = SymmetricKey(data: Data(password.utf8))
        var current = Data(HMAC<SHA256>.authenticationCode(for: salt, using: key))
        for _ in 1..<iterations {
            current = Data(HMAC<SHA256>.authenticationCode(for: current, using: key))
        }
        return current
    }

    private func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) {
            diff |= (x ^ y)
        }
        return diff == 0
    }
}
