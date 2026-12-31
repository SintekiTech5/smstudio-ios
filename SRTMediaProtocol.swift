import Foundation

enum SRTMediaError: LocalizedError, Equatable {
    case invalidSize
    case invalidFragment
    case invalidHeader
    case invalidPayload
    case unsupportedMessage

    var errorDescription: String? {
        switch self {
        case .invalidSize: return "The SRT media message has an invalid size."
        case .invalidFragment: return "The SRT media fragment is invalid."
        case .invalidHeader: return "The SRT media header is invalid."
        case .invalidPayload: return "The SRT media payload is invalid."
        case .unsupportedMessage: return "The SRT media message type is unsupported."
        }
    }
}

struct SRTVideoMessage: Equatable {
    let width: Int
    let height: Int
    let presentationTimeUs: UInt64
    let accessUnit: Data
    let rotationDegrees: Int?
    let isPortrait: Bool?
    let deviceOrientationDegrees: Int?
}

final class SRTMediaReassembler {
    private(set) var sequence: UInt32?
    private var expectedFragments = 0
    private var expectedLength = 0
    private var nextFragment = 0
    private var message: Data?

    static let fragmentMagic: UInt32 = 0x4d434146
    static let ordinaryMagic: UInt32 = 0x4d434155
    static let maximumMessageBytes = 8 * 1024 * 1024 + 24
    static let maximumSRTMessageBytes = 1316
    static let fragmentHeaderBytes = 16
    static let fragmentPayloadBytes = maximumSRTMessageBytes - fragmentHeaderBytes

    func accept(_ packet: Data) throws -> Data? {
        guard packet.count >= 4 else {
            reset()
            return packet
        }
        let magic = packet.readLittleEndianUInt32(at: 0)
        guard magic == Self.fragmentMagic else {
            reset()
            return packet
        }
        guard packet.count > Self.fragmentHeaderBytes,
              packet.count <= Self.maximumSRTMessageBytes else {
            reset()
            throw SRTMediaError.invalidSize
        }

        let packetSequence = packet.readLittleEndianUInt32(at: 4)
        let fragmentIndex = Int(packet.readLittleEndianUInt16(at: 8))
        let fragmentCount = Int(packet.readLittleEndianUInt16(at: 10))
        let totalLength = Int(packet.readLittleEndianUInt32(at: 12))
        let validCount = totalLength > 0
            ? (totalLength + Self.fragmentPayloadBytes - 1) / Self.fragmentPayloadBytes
            : 0
        let expectedPayloadLength = fragmentIndex < fragmentCount
            ? min(Self.fragmentPayloadBytes, totalLength - fragmentIndex * Self.fragmentPayloadBytes)
            : -1
        guard totalLength > 0,
              totalLength <= Self.maximumMessageBytes,
              fragmentCount == validCount,
              fragmentIndex >= 0 && fragmentIndex < fragmentCount,
              expectedPayloadLength >= 0,
              packet.count - Self.fragmentHeaderBytes == expectedPayloadLength else {
            reset()
            throw SRTMediaError.invalidFragment
        }

        if message == nil {
            guard fragmentIndex == 0 else { return nil }
            sequence = packetSequence
            expectedFragments = fragmentCount
            expectedLength = totalLength
            nextFragment = 0
            message = Data(count: totalLength)
        }

        if let sequence, packetSequence != sequence {
            reset()
            guard fragmentIndex == 0 else { return nil }
            self.sequence = packetSequence
            expectedFragments = fragmentCount
            expectedLength = totalLength
            nextFragment = 0
            message = Data(count: totalLength)
        } else if fragmentCount != expectedFragments
                    || totalLength != expectedLength
                    || fragmentIndex != nextFragment {
            reset()
            guard fragmentIndex == 0 else { return nil }
            sequence = packetSequence
            expectedFragments = fragmentCount
            expectedLength = totalLength
            nextFragment = 0
            message = Data(count: totalLength)
        }

        guard var result = message else { throw SRTMediaError.invalidFragment }
        let payload = packet.subdata(in: Self.fragmentHeaderBytes..<packet.count)
        let offset = fragmentIndex * Self.fragmentPayloadBytes
        result.replaceSubrange(offset..<offset + payload.count, with: payload)
        message = result
        nextFragment += 1
        if nextFragment == expectedFragments {
            let complete = result
            reset()
            return complete
        }
        return nil
    }

    private func reset() {
        sequence = nil
        expectedFragments = 0
        expectedLength = 0
        nextFragment = 0
        message = nil
    }
}

final class SRTMediaProtocol {
    static func parseRemoteAudio(_ message: Data) throws -> (presentationTimeUs: UInt64, pcm: Data)? {
        guard message.count >= 5 else { throw SRTMediaError.invalidHeader }
        guard message.readLittleEndianUInt32(at: 0) == SRTMediaReassembler.ordinaryMagic,
              message[4] == 2 else { return nil }
        guard message.count == 13 + 1920 * 2 else { throw SRTMediaError.invalidSize }
        let presentationTimeUs = message.readLittleEndianUInt64(at: 5)
        return (
            presentationTimeUs,
            message.subdata(in: 13..<message.count)
        )
    }

    static func parseVideo(_ message: Data) throws -> SRTVideoMessage? {
        guard message.count >= 5 else { throw SRTMediaError.invalidHeader }
        guard message.readLittleEndianUInt32(at: 0) == SRTMediaReassembler.ordinaryMagic else {
            return nil
        }

        let type = Int(message[4])
        if type == 6 {
            guard message.count >= 7 else { throw SRTMediaError.invalidHeader }
            let length = Int(message[5])
            guard length > 0, length <= 64, message.count == 6 + length else {
                throw SRTMediaError.invalidHeader
            }
            return nil
        }
        if type == 2 || type == 4 {
            return nil
        }

        let hasRotation = type == 3 || type == 5 || type == 7
        let hasPortrait = type == 5 || type == 7
        let hasDeviceOrientation = type == 7
        let headerBytes: Int
        if hasDeviceOrientation {
            headerBytes = 24
        } else if hasPortrait {
            headerBytes = 23
        } else if hasRotation {
            headerBytes = 22
        } else if type == 1 {
            headerBytes = 21
        } else {
            throw SRTMediaError.unsupportedMessage
        }
        guard message.count > headerBytes else { throw SRTMediaError.invalidPayload }

        var offset = 5
        let rotation: Int?
        if hasRotation {
            let index = Int(message[offset])
            guard index <= 3 else { throw SRTMediaError.invalidHeader }
            rotation = index * 90
            offset += 1
        } else {
            rotation = nil
        }
        let isPortrait: Bool?
        if hasPortrait {
            switch Int(message[offset]) {
            case 0: isPortrait = false
            case 1: isPortrait = true
            default: throw SRTMediaError.invalidHeader
            }
            offset += 1
        } else {
            isPortrait = nil
        }
        let deviceOrientation: Int?
        if hasDeviceOrientation {
            let index = Int(message[offset])
            guard index <= 3 else { throw SRTMediaError.invalidHeader }
            deviceOrientation = index * 90
            offset += 1
        } else {
            deviceOrientation = nil
        }

        let width = Int(message.readLittleEndianUInt32(at: offset))
        offset += 4
        let height = Int(message.readLittleEndianUInt32(at: offset))
        offset += 4
        let presentationTimeUs = message.readLittleEndianUInt64(at: offset)
        guard width > 0, height > 0, message.count >= headerBytes else {
            throw SRTMediaError.invalidHeader
        }
        return SRTVideoMessage(
            width: width,
            height: height,
            presentationTimeUs: presentationTimeUs,
            accessUnit: message.subdata(in: headerBytes..<message.count),
            rotationDegrees: rotation,
            isPortrait: isPortrait,
            deviceOrientationDegrees: deviceOrientation
        )
    }

    static func parseRemoteDeviceID(_ message: Data) -> String? {
        guard message.count >= 6,
              message.readLittleEndianUInt32(at: 0) == SRTMediaReassembler.ordinaryMagic,
              message[4] == 6 else { return nil }
        let length = Int(message[5])
        guard length > 0, length <= 64, message.count == 6 + length,
              let deviceID = String(data: message.subdata(in: 6..<message.count), encoding: .ascii),
              deviceID.utf8.allSatisfy({ $0 >= 33 && $0 <= 126 }) else { return nil }
        return deviceID
    }
}

final class RawH264AccessUnitAssembler {
    private var pending = Data()

    func accept(_ chunk: Data) throws -> [Data] {
        guard !chunk.isEmpty else { return [] }
        if pending.count + chunk.count > 8 * 1024 * 1024 {
            pending.removeAll(keepingCapacity: false)
            throw SRTMediaError.invalidPayload
        }
        pending.append(chunk)
        let boundaries = findANDBoundaries(in: pending)
        guard boundaries.count >= 2 else { return [] }
        var accessUnits: [Data] = []
        var start = 0
        for boundary in boundaries.dropFirst() {
            if boundary > start {
                accessUnits.append(pending.subdata(in: start..<boundary))
            }
            start = boundary
        }
        pending = pending.subdata(in: start..<pending.count)
        return accessUnits
    }

    private func findANDBoundaries(in bytes: Data) -> [Int] {
        var boundaries: [Int] = []
        var index = 0
        while index + 3 < bytes.count {
            var prefixLength = 0
            if bytes[index] == 0 && bytes[index + 1] == 0 &&
                bytes[index + 2] == 1 {
                prefixLength = 3
            } else if index + 4 < bytes.count &&
                        bytes[index] == 0 && bytes[index + 1] == 0 &&
                        bytes[index + 2] == 0 && bytes[index + 3] == 1 {
                prefixLength = 4
            }
            if prefixLength > 0 {
                let nalHeaderIndex = index + prefixLength
                if nalHeaderIndex < bytes.count &&
                    (Int(bytes[nalHeaderIndex]) & 0x1f) == 9 {
                    boundaries.append(index)
                }
                index = nalHeaderIndex + 1
            } else {
                index += 1
            }
        }
        return boundaries
    }
}

private extension Data {
    func readLittleEndianUInt16(at offset: Int) -> UInt16 {
        UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }

    func readLittleEndianUInt32(at offset: Int) -> UInt32 {
        UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }

    func readLittleEndianUInt64(at offset: Int) -> UInt64 {
        var value: UInt64 = 0
        for index in 0..<8 {
            value |= UInt64(self[offset + index]) << UInt64(index * 8)
        }
        return value
    }
}
