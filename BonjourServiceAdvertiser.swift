import Foundation

struct BonjourServiceConfiguration: Equatable {
    let name: String
    let type: String
    let domain: String

    static let master = BonjourServiceConfiguration(
        name: "SMSTUDIO",
        type: "_multicam-srt._tcp.",
        domain: "local."
    )
}

final class BonjourServiceAdvertiser: NSObject {
    private(set) var isPublished = false
    private(set) var isPublishing = false
    private var service: NetService?

    var onPublished: (() -> Void)?
    var onError: ((Error) -> Void)?

    func publish(port: UInt16) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.publish(port: port) }
            return
        }
        stop()

        let configuration = BonjourServiceConfiguration.master
        let service = NetService(
            domain: configuration.domain,
            type: configuration.type,
            name: configuration.name,
            port: Int32(port)
        )
        self.service = service
        isPublishing = true
        service.delegate = self
        service.schedule(in: .main, forMode: .common)
        service.publish()
    }

    func stop() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.stop() }
            return
        }
        isPublished = false
        isPublishing = false
        guard let service else { return }
        service.stop()
        service.delegate = nil
        service.remove(from: .main, forMode: .common)
        self.service = nil
    }
}

extension BonjourServiceAdvertiser: NetServiceDelegate {
    func netServiceDidPublish(_ sender: NetService) {
        guard sender === service else { return }
        guard sender.name == BonjourServiceConfiguration.master.name else {
            stop()
            onError?(BonjourServiceError.nameConflict)
            return
        }
        isPublished = true
        onPublished?()
    }

    func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        guard sender === service else { return }
        isPublished = false
        isPublishing = false
        let code = errorDict[NetService.errorCode]?.intValue
        onError?(BonjourServiceError.registrationFailed(code))
    }
}

enum BonjourServiceError: LocalizedError, Equatable {
    case nameConflict
    case registrationFailed(Int?)

    var errorDescription: String? {
        switch self {
        case .nameConflict:
            return "The required Bonjour service name is already in use."
        case .registrationFailed(let code):
            if let code {
                return "Bonjour registration failed with error \(code). Check Local Network access."
            }
            return "Bonjour registration failed. Check Local Network access."
        }
    }
}
