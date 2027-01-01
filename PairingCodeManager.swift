import CryptoKit
import Foundation
import Security

struct PairingSession: Equatable {
    let code: String
    let passphrase: String
}

enum PairingCodeError: LocalizedError, Equatable {
    case invalidCode
    case generationFailed

    var errorDescription: String? {
        switch self {
        case .invalidCode:
            return "Pairing code must contain exactly six ASCII digits."
        case .generationFailed:
            return "A unique pairing code could not be generated."
        }
    }
}

final class PairingCodeManager {
    private let codeGenerator: () -> String
    private var previousCode: String?
    private(set) var currentSession: PairingSession?

    init(codeGenerator: @escaping () -> String = PairingCodeManager.generateRandomCode) {
        self.codeGenerator = codeGenerator
    }

    @discardableResult
    func beginSession() throws -> PairingSession {
        if let currentSession {
            return currentSession
        }

        for _ in 0..<100 {
            let candidate = codeGenerator()
            guard Self.isValid(candidate), candidate != previousCode else { continue }
            let session = PairingSession(
                code: candidate,
                passphrase: try Self.passphrase(for: candidate)
            )
            previousCode = candidate
            currentSession = session
            return session
        }
        throw PairingCodeError.generationFailed
    }

    func endSession() {
        currentSession = nil
    }

    func validates(_ candidate: String) -> Bool {
        guard Self.isValid(candidate), let currentSession else { return false }
        return candidate == currentSession.code
    }

    static func isValid(_ code: String) -> Bool {
        code.utf8.count == 6 && code.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
    }

    static func isValidPassphrase(_ passphrase: String) -> Bool {
        passphrase.utf8.count == 64
            && passphrase.utf8.allSatisfy {
                ($0 >= 48 && $0 <= 57) || ($0 >= 97 && $0 <= 102)
            }
    }

    static func passphrase(for code: String) throws -> String {
        guard isValid(code) else { throw PairingCodeError.invalidCode }
        let input = Data("SMSTUDIO-SRT-v1:\(code)".utf8)
        return SHA256.hash(data: input)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    static func generateRandomCode() -> String {
        var bytes = [UInt8](repeating: 0, count: 4)
        let byteCount = bytes.count
        let generated = bytes.withUnsafeMutableBytes { pointer -> Bool in
            guard let baseAddress = pointer.baseAddress else { return false }
            return SecRandomCopyBytes(kSecRandomDefault, byteCount, baseAddress) == errSecSuccess
        }
        guard generated else {
            return "000000"
        }
        let value = bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) } % 1_000_000
        return String(format: "%06d", value)
    }
}
