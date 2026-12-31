import XCTest
@testable import SMStudio

final class MasterSRTListenerTests: XCTestCase {
    private let passphrase =
        "260e766f3a21903eb06282e54199ed39bb40879f3599804b7903f3bb564de407"

    func testInvalidPassphraseFailsBeforeNativeListenerStartup() {
        let listener = MasterSRTListener()
        let failed = expectation(description: "Invalid passphrase is rejected")
        listener.start(
            port: 0,
            passphrase: "invalid",
            configurationMessage: Data([1]),
            callbacks: callbacks(
                onReady: { _ in XCTFail("Listener unexpectedly started.") },
                onListenerError: { _ in failed.fulfill() }
            )
        )
        wait(for: [failed], timeout: 3)
    }

    func testListenerCanStartAndStopRepeatedly() throws {
        let listener = MasterSRTListener()
        let completed = expectation(description: "Listener completes repeated lifecycle")
        let configurationMessage = try MasterVideoConfiguration.androidDefault.encodedMessage()

        func startCycle(_ remaining: Int) {
            listener.start(
                port: 0,
                passphrase: passphrase,
                configurationMessage: configurationMessage,
                callbacks: callbacks(
                    onReady: { port in
                        XCTAssertGreaterThan(port, 0)
                        listener.stop {
                            if remaining == 1 {
                                completed.fulfill()
                            } else {
                                startCycle(remaining - 1)
                            }
                        }
                    },
                    onListenerError: { error in
                        XCTFail("Listener lifecycle failed: \(error.localizedDescription)")
                        completed.fulfill()
                    }
                )
            )
        }

        startCycle(3)
        wait(for: [completed], timeout: 15)
    }

    func testListenerAcceptsCallerUsingAndroidPassphrase() throws {
        let listener = MasterSRTListener()
        let transport = SRTTransport()
        let connected = expectation(description: "Compatible caller is accepted")
        let stopped = expectation(description: "Listener stops after caller connects")
        let configurationMessage = try MasterVideoConfiguration.androidDefault.encodedMessage()

        listener.start(
            port: 0,
            passphrase: passphrase,
            configurationMessage: configurationMessage,
            callbacks: callbacks(
                onReady: { port in
                    transport.connect(
                        host: "127.0.0.1",
                        port: Int(port),
                        passphrase: self.passphrase
                    ) { error in
                        if let error {
                            XCTFail("Compatible caller failed to connect: \(error.localizedDescription)")
                        }
                    }
                },
                onConnectionCountChanged: { count in
                    guard count == 1 else { return }
                    connected.fulfill()
                    transport.disconnect()
                    listener.stop { stopped.fulfill() }
                },
                onListenerError: { error in
                    XCTFail("Listener failed: \(error.localizedDescription)")
                    connected.fulfill()
                    listener.stop { stopped.fulfill() }
                },
                onConnectionError: { error in
                    XCTFail("Caller connection failed: \(error.localizedDescription)")
                    connected.fulfill()
                    listener.stop { stopped.fulfill() }
                }
            )
        )

        wait(for: [connected, stopped], timeout: 20)
        transport.disconnect()
    }

    private func callbacks(
        onReady: @escaping (UInt16) -> Void,
        onConnectionCountChanged: @escaping (Int) -> Void = { _ in },
        onConnectionError: @escaping (Error) -> Void = { _ in },
        onListenerError: @escaping (Error) -> Void
    ) -> MasterSRTListener.Callbacks {
        MasterSRTListener.Callbacks(
            onReady: onReady,
            onConnectionCountChanged: onConnectionCountChanged,
            onConnectionError: onConnectionError,
            onListenerError: onListenerError
        )
    }
}
