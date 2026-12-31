import Foundation

final class MasterSRTListener {
    struct Callbacks {
        let onReady: (UInt16) -> Void
        let onConnectionCountChanged: (Int) -> Void
        let onConnectionError: (Error) -> Void
        let onListenerError: (Error) -> Void
        let onConnectionOpened: (UUID) -> Void
        let onConnectionClosed: (UUID) -> Void
        let onMediaPacket: (UUID, Data) -> Void

        init(
            onReady: @escaping (UInt16) -> Void,
            onConnectionCountChanged: @escaping (Int) -> Void = { _ in },
            onConnectionError: @escaping (Error) -> Void = { _ in },
            onListenerError: @escaping (Error) -> Void,
            onConnectionOpened: @escaping (UUID) -> Void = { _ in },
            onConnectionClosed: @escaping (UUID) -> Void = { _ in },
            onMediaPacket: @escaping (UUID, Data) -> Void = { _, _ in }
        ) {
            self.onReady = onReady
            self.onConnectionCountChanged = onConnectionCountChanged
            self.onConnectionError = onConnectionError
            self.onListenerError = onListenerError
            self.onConnectionOpened = onConnectionOpened
            self.onConnectionClosed = onConnectionClosed
            self.onMediaPacket = onMediaPacket
        }
    }

    private static let maximumConnections = 4
    private static let acceptTimeoutMilliseconds: Int32 = 500
    private static let receiveTimeoutMilliseconds: Int32 = 500
    private static let receiveBufferBytes = 1316

    private let controlQueue = DispatchQueue(label: "com.masterswitcher.master-srt.control")
    private let acceptQueue = DispatchQueue(label: "com.masterswitcher.master-srt.accept")
    private let stateLock = NSLock()
    private var listenerHandle: Int?
    private var boundPort: UInt16?
    private var runningGeneration: UInt64 = 0
    private var isRunning = false
    private var isStopping = false
    private var clients: [UUID: ClientConnection] = [:]
    private var callbacks: Callbacks?
    private var stopCompletions: [() -> Void] = []

    var runningPort: UInt16? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return isRunning ? boundPort : nil
    }

    func start(
        port: UInt16,
        passphrase: String,
        configurationMessage: Data,
        callbacks: Callbacks
    ) {
        controlQueue.async { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            let alreadyRunning = self.isRunning
            let currentPort = self.boundPort
            let stopping = self.isStopping
            self.stateLock.unlock()

            if alreadyRunning, let currentPort {
                self.deliver { callbacks.onReady(currentPort) }
                return
            }
            guard !stopping else {
                self.deliver {
                    callbacks.onListenerError(MasterSRTListenerError.stillStopping)
                }
                return
            }
            guard PairingCodeManager.isValidPassphrase(passphrase),
                  !configurationMessage.isEmpty else {
                self.deliver {
                    callbacks.onListenerError(MasterSRTListenerError.invalidConfiguration)
                }
                return
            }

            var handle = 0
            var boundPort: UInt16 = 0
            var lastError = "Native listener startup failed."
            var started = false
            for attempt in 0..<3 {
                var errorBuffer = [CChar](repeating: 0, count: 512)
                let result = passphrase.withCString { passphrasePointer in
                    errorBuffer.withUnsafeMutableBufferPointer { errorPointer in
                        rnc_srt_listener_create(
                            port,
                            passphrasePointer,
                            &handle,
                            &boundPort,
                            errorPointer.baseAddress,
                            errorPointer.count
                        )
                    }
                }
                if result == 0 {
                    started = true
                    break
                }
                lastError = String(cString: errorBuffer)
                if attempt < 2 {
                    Thread.sleep(forTimeInterval: 0.150)
                }
            }
            guard started else {
                self.deliver {
                    callbacks.onListenerError(
                        MasterSRTListenerError.native(lastError)
                    )
                }
                return
            }

            self.stateLock.lock()
            self.callbacks = callbacks
            self.listenerHandle = handle
            self.boundPort = boundPort
            self.runningGeneration &+= 1
            let generation = self.runningGeneration
            self.isRunning = true
            self.stateLock.unlock()

            self.deliver { callbacks.onReady(boundPort) }
            self.acceptQueue.async { [weak self] in
                self?.acceptLoop(
                    listenerHandle: handle,
                    generation: generation,
                    configurationMessage: configurationMessage
                )
            }
        }
    }

    func stop(completion: (() -> Void)? = nil) {
        controlQueue.async { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            if let completion {
                self.stopCompletions.append(completion)
            }
            if self.isStopping {
                self.stateLock.unlock()
                return
            }
            guard let handle = self.listenerHandle else {
                self.stateLock.unlock()
                self.finishStopIfNeeded()
                return
            }
            self.isStopping = true
            self.isRunning = false
            self.runningGeneration &+= 1
            self.listenerHandle = nil
            self.boundPort = nil
            let activeClients = Array(self.clients.values)
            let closedCallbacks = self.callbacks
            self.clients.removeAll()
            self.stateLock.unlock()

            activeClients.forEach { $0.close() }
            let closedIDs = activeClients.map(\.id)
            self.deliver {
                closedIDs.forEach { closedCallbacks?.onConnectionClosed($0) }
            }
            rnc_srt_listener_stop(handle)
            self.acceptQueue.async { [weak self] in
                rnc_srt_listener_destroy(handle)
                guard let self else { return }
                self.controlQueue.async {
                    self.stateLock.lock()
                    self.isStopping = false
                    let completions = self.stopCompletions
                    self.stopCompletions.removeAll()
                    self.stateLock.unlock()
                    self.deliver { completions.forEach { $0() } }
                }
            }
        }
    }

    private func acceptLoop(
        listenerHandle: Int,
        generation: UInt64,
        configurationMessage: Data
    ) {
        while isCurrent(listenerHandle: listenerHandle, generation: generation) {
            var socket: Int32 = -1
            var errorBuffer = [CChar](repeating: 0, count: 512)
            let result = errorBuffer.withUnsafeMutableBufferPointer { errorPointer in
                rnc_srt_listener_accept(
                    listenerHandle,
                    Self.acceptTimeoutMilliseconds,
                    &socket,
                    errorPointer.baseAddress,
                    errorPointer.count
                )
            }

            if result == RNC_SRT_ACCEPT_TIMEOUT {
                continue
            }
            if result == RNC_SRT_ACCEPT_STOPPED
                || !isCurrent(listenerHandle: listenerHandle, generation: generation) {
                return
            }
            guard result == 0 else {
                reportListenerError(
                    MasterSRTListenerError.native(String(cString: errorBuffer)),
                    generation: generation
                )
                return
            }

            let connection = ClientConnection(socket: socket)
            guard register(connection, generation: generation) else {
                connection.close()
                continue
            }

            guard send(configurationMessage, to: connection) else {
                remove(connection, generation: generation)
                reportConnectionError(
                    MasterSRTListenerError.configurationSendFailed,
                    generation: generation
                )
                continue
            }

            notifyConnectionCount(generation: generation)
            self.deliverConnectionOpened(connection.id, generation: generation)
            connection.readQueue.async { [weak self, weak connection] in
                guard let self, let connection else { return }
                self.drainIncomingMessages(from: connection, generation: generation)
            }
        }
    }

    private func drainIncomingMessages(from connection: ClientConnection, generation: UInt64) {
        var receiveBuffer = [UInt8](repeating: 0, count: Self.receiveBufferBytes)
        while isCurrent(generation: generation), !connection.isClosed {
            var bytesRead: Int32 = 0
            var errorBuffer = [CChar](repeating: 0, count: 512)
            let result = receiveBuffer.withUnsafeMutableBufferPointer { receivePointer in
                errorBuffer.withUnsafeMutableBufferPointer { errorPointer in
                    rnc_srt_receive(
                        connection.socket,
                        receivePointer.baseAddress,
                        receivePointer.count,
                        Self.receiveTimeoutMilliseconds,
                        &bytesRead,
                        errorPointer.baseAddress,
                        errorPointer.count
                    )
                }
            }
            if result == RNC_SRT_TIMEOUT {
                continue
            }
            guard result == 0, bytesRead > 0 else {
                if isCurrent(generation: generation) {
                    reportConnectionError(
                        MasterSRTListenerError.native(String(cString: errorBuffer)),
                        generation: generation
                    )
                }
                remove(connection, generation: generation)
                return
            }
            let packet = Data(bytes: receiveBuffer, count: Int(bytesRead))
            reportMediaPacket(packet, from: connection, generation: generation)
        }
        remove(connection, generation: generation)
    }

    private func deliverConnectionOpened(_ id: UUID, generation: UInt64) {
        stateLock.lock()
        let callbacks = runningGeneration == generation ? self.callbacks : nil
        stateLock.unlock()
        deliver { callbacks?.onConnectionOpened(id) }
    }

    private func reportMediaPacket(_ packet: Data, from connection: ClientConnection, generation: UInt64) {
        stateLock.lock()
        let callbacks = runningGeneration == generation ? self.callbacks : nil
        stateLock.unlock()
        deliver { callbacks?.onMediaPacket(connection.id, packet) }
    }

    private func send(_ bytes: Data, to connection: ClientConnection) -> Bool {
        guard !connection.isClosed else { return false }
        return bytes.withUnsafeBytes { buffer in
            guard let baseAddress = buffer.bindMemory(to: UInt8.self).baseAddress else {
                return false
            }
            return rnc_srt_send(connection.socket, baseAddress, buffer.count) == buffer.count
        }
    }

    private func register(_ connection: ClientConnection, generation: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard isRunning, runningGeneration == generation,
              clients.count < Self.maximumConnections else {
            return false
        }
        clients[connection.id] = connection
        return true
    }

    private func remove(_ connection: ClientConnection, generation: UInt64) {
        stateLock.lock()
        let removed = clients.removeValue(forKey: connection.id) != nil
        let shouldNotify = removed && runningGeneration == generation
        let count = clients.count
        let callbacks = self.callbacks
        stateLock.unlock()
        connection.close()
        if shouldNotify {
            deliver {
                callbacks?.onConnectionCountChanged(count)
                callbacks?.onConnectionClosed(connection.id)
            }
        }
    }

    private func notifyConnectionCount(generation: UInt64) {
        stateLock.lock()
        let shouldNotify = isRunning && runningGeneration == generation
        let count = clients.count
        let callbacks = self.callbacks
        stateLock.unlock()
        guard shouldNotify else { return }
        deliver { callbacks?.onConnectionCountChanged(count) }
    }

    private func reportListenerError(_ error: Error, generation: UInt64) {
        stateLock.lock()
        let callbacks = runningGeneration == generation ? self.callbacks : nil
        stateLock.unlock()
        deliver { callbacks?.onListenerError(error) }
    }

    private func reportConnectionError(_ error: Error, generation: UInt64) {
        stateLock.lock()
        let callbacks = runningGeneration == generation ? self.callbacks : nil
        stateLock.unlock()
        deliver { callbacks?.onConnectionError(error) }
    }

    private func isCurrent(listenerHandle: Int? = nil, generation: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return isRunning && runningGeneration == generation
            && (listenerHandle == nil || self.listenerHandle == listenerHandle)
    }

    private func finishStopIfNeeded() {
        stateLock.lock()
        let completions = stopCompletions
        stopCompletions.removeAll()
        stateLock.unlock()
        deliver { completions.forEach { $0() } }
    }

    private func deliver(_ operation: @escaping () -> Void) {
        DispatchQueue.main.async(execute: operation)
    }
}

private final class ClientConnection {
    let id = UUID()
    let socket: Int32
    let readQueue: DispatchQueue
    private let lock = NSLock()
    private var closed = false

    init(socket: Int32) {
        self.socket = socket
        self.readQueue = DispatchQueue(
            label: "com.masterswitcher.master-srt.client.\(UUID().uuidString)"
        )
    }

    var isClosed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return closed
    }

    func close() {
        lock.lock()
        guard !closed else {
            lock.unlock()
            return
        }
        closed = true
        lock.unlock()
        rnc_srt_close(socket)
    }
}

enum MasterSRTListenerError: LocalizedError {
    case invalidConfiguration
    case stillStopping
    case native(String)
    case configurationSendFailed

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "The SRT listener configuration is invalid."
        case .stillStopping:
            return "The SRT listener is still shutting down."
        case .native(let message):
            return message.isEmpty ? "The SRT listener operation failed." : message
        case .configurationSendFailed:
            return "The Master connection configuration could not be sent."
        }
    }
}
