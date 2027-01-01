import Foundation

enum MasterVideoConfigurationError: Error {
    case invalidConfiguration
}

struct MasterVideoConfiguration: Equatable {
    let width: Int
    let height: Int
    let frameRate: Int
    let bitrate: Int
    let aspectRatio: Double
    let configVersion: Int

    static let androidDefault = MasterVideoConfiguration(
        width: 1920,
        height: 1080,
        frameRate: 30,
        bitrate: 4_000_000,
        aspectRatio: 1920.0 / 1080.0,
        configVersion: 1
    )

    func encodedMessage() throws -> Data {
        guard configVersion > 0,
              width >= 1280,
              height >= 720,
              width > height,
              frameRate > 0,
              frameRate <= 30,
              bitrate >= 1_000_000,
              bitrate <= 5_000_000,
              aspectRatio.isFinite,
              aspectRatio > 0,
              abs(aspectRatio - Double(width) / Double(height)) < 0.01 else {
            throw MasterVideoConfigurationError.invalidConfiguration
        }

        var message = Data()
        message.reserveCapacity(37)
        message.append(contentsOf: [0x41, 0x55, 0x43, 0x4d])
        message.append(4)
        message.appendLittleEndian(Int32(configVersion))
        message.appendLittleEndian(Int32(width))
        message.appendLittleEndian(Int32(height))
        message.appendLittleEndian(Int32(frameRate))
        message.appendLittleEndian(Int32(bitrate))
        message.appendLittleEndian(Int32(aspectRatio * 1000))
        message.append(contentsOf: [0, 0, 0, 0])
        message.appendLittleEndian(Int32(0))
        return message
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var littleEndianValue = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndianValue) { bytes in
            append(contentsOf: bytes)
        }
    }
}
