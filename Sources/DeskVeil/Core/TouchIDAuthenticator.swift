import Foundation
import LocalAuthentication

enum TouchIDAvailability: Equatable {
    case available
    case notEnrolled
    case lockedOut
    case unavailable(String)

    var isUsable: Bool {
        if case .available = self { return true }
        return false
    }

    var descriptionText: String {
        switch self {
        case .available:
            return "Touch ID 可用，锁屏时可通过指纹快速解锁。"
        case .notEnrolled:
            return "请先在 macOS 系统设置的「触控 ID」中录入指纹。"
        case .lockedOut:
            return "Touch ID 暂时锁定，请使用应用密码解锁。"
        case .unavailable(let reason):
            return reason.isEmpty ? "当前 Mac 暂不可用 Touch ID，可使用应用密码解锁。" : reason
        }
    }
}

final class TouchIDAuthenticator {
    func checkAvailability() -> TouchIDAvailability {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            return .available
        }
        guard let laError = error as? LAError else {
            return .unavailable(error?.localizedDescription ?? "")
        }
        switch laError.code {
        case .biometryNotEnrolled:
            return .notEnrolled
        case .biometryLockout:
            return .lockedOut
        default:
            return .unavailable(laError.localizedDescription)
        }
    }

    func authenticateWithBiometrics(reason: String = "解锁静幕（DeskVeil）") async -> Result<Void, Error> {
        let context = LAContext()
        context.localizedFallbackTitle = "使用应用密码"
        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, error in
                if success {
                    continuation.resume(returning: .success(()))
                } else {
                    continuation.resume(returning: .failure(error ?? NSError(domain: "DeskVeil.TouchID", code: -1, userInfo: [NSLocalizedDescriptionKey: "指纹验证未通过"])))
                }
            }
        }
    }

    func authenticateDeviceOwnerForReset(reason: String = "验证身份以重置静幕应用密码") async -> Result<Void, Error> {
        let context = LAContext()
        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, error in
                if success {
                    continuation.resume(returning: .success(()))
                } else {
                    continuation.resume(returning: .failure(error ?? NSError(domain: "DeskVeil.Auth", code: -1, userInfo: [NSLocalizedDescriptionKey: "系统身份验证未通过"])))
                }
            }
        }
    }
}
