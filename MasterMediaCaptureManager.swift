import AVFoundation
import Combine
import CoreMedia
import Foundation
import UIKit

enum MasterMediaCaptureKind: String, Codable, Equatable {
    case recording
    case clip
}

enum MasterMediaCaptureStatus: Equatable {
    case idle
    case initializing
    case recording
    case paused
    case finalizing
    case failed
}

struct MasterMediaItem: Identifiable, Equatable {
    let id: UUID
    let kind: MasterMediaCaptureKind
    let url: URL
    let createdAt: Date
    var fileSizeBytes: Int64

    var displayName: String {
        url.deletingPathExtension().lastPathComponent
    }
}

final class MasterMediaLibrary: ObservableObject {
    @Published private(set) var recordings: [MasterMediaItem] = []
    @Published private(set) var clips: [MasterMediaItem] = []
    @Published private(set) var errorMessage: String?

    let rootURL: URL
    private let recordingsURL: URL
    private let clipsURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        rootURL = documents.appendingPathComponent("SMStudio", isDirectory: true)
        recordingsURL = rootURL.appendingPathComponent("Recordings", isDirectory: true)
        clipsURL = rootURL.appendingPathComponent("Clips", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: recordingsURL,
                                                    withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: clipsURL,
                                                    withIntermediateDirectories: true)
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    func refresh() {
        recordings = load(from: recordingsURL, kind: .recording)
        clips = load(from: clipsURL, kind: .clip)
    }

    @discardableResult
    func delete(_ item: MasterMediaItem) -> Bool {
        do {
            try FileManager.default.removeItem(at: item.url)
            refresh()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func validate(_ item: MasterMediaItem) -> Bool {
        guard FileManager.default.fileExists(atPath: item.url.path) else { return false }
        let size = (try? item.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return size > 100
    }

    private func load(from directory: URL, kind: MasterMediaCaptureKind) -> [MasterMediaItem] {
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            errorMessage = error.localizedDescription
            return []
        }
        return urls.compactMap { url in
            guard url.pathExtension.lowercased() == "mp4" else { return nil }
            let values = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey])
            return MasterMediaItem(
                id: UUID(),
                kind: kind,
                url: url,
                createdAt: values?.creationDate ?? Date(timeIntervalSince1970: 0),
                fileSizeBytes: Int64(values?.fileSize ?? 0)
            )
        }.sorted { $0.createdAt > $1.createdAt }
    }
}

private enum MediaWriteItem {
    case video(CMSampleBuffer, segment: UInt64)
    case audio(CMSampleBuffer, segment: UInt64)
}

private final class MediaWriterSession {
    let id = UUID()
    let kind: MasterMediaCaptureKind
    let writerQueue = DispatchQueue(
        label: "com.masterswitcher.media-writer",
        qos: .utility
    )
    private let maximumQueuedSamples = 256
    private var queuedSamples = 0
    private var queue: [MediaWriteItem] = []
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var startedSession = false
    private var accepting = true
    private var paused = false
    private var startTime = CMTime.invalid
    private var stopRequested = false
    private var currentSegment: UInt64 = 0
    private var lastAdjustedSegment: UInt64 = 0
    private var timestampOffset = CMTime.zero
    private var lastSourcePresentationTime = CMTime.invalid
    private var finishStarted = false
    private var finishCompleted = false
    private var finalizationWatchdog: DispatchSourceTimer?
    private var drainTimer: DispatchSourceTimer?
    private var finalizationError: Error?
    private let url: URL
    private var onFinished: ((URL, Error?) -> Void)?
    private let videoWidth: Int
    private let videoHeight: Int
    private let frameRate: Int

    init(kind: MasterMediaCaptureKind, url: URL,
         videoWidth: Int,
         videoHeight: Int,
         frameRate: Int,
         onFinished: ((URL, Error?) -> Void)? = nil) {
        self.kind = kind
        self.url = url
        self.videoWidth = videoWidth
        self.videoHeight = videoHeight
        self.frameRate = frameRate
        self.onFinished = onFinished
    }

    func start() throws {
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: videoWidth,
            AVVideoHeightKey: videoHeight,
            AVVideoAverageBitRateKey: 8_000_000,
            AVVideoExpectedSourceFrameRateKey: frameRate
        ]
        let videoInput = AVAssetWriterInput(mediaType: .video,
                                            outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = true
        videoInput.mediaTimeScale = 1_000_000

        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128_000
        ]
        let audioInput = AVAssetWriterInput(mediaType: .audio,
                                            outputSettings: audioSettings)
        audioInput.expectsMediaDataInRealTime = true
        audioInput.mediaTimeScale = 1_000_000

        if writer.canAdd(videoInput) { writer.add(videoInput) }
        if writer.canAdd(audioInput) { writer.add(audioInput) }
        guard writer.startWriting() == true else {
            throw writer.error ?? NSError(
                domain: "MasterMediaCapture",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Unable to initialize the media writer."]
            )
        }
        self.writer = writer
        self.videoInput = videoInput
        self.audioInput = audioInput
    }

    func setPaused(_ value: Bool) {
        writerQueue.async { [weak self] in
            guard let self, self.paused != value else { return }
            if value {
                self.drainQueue()
            } else {
                self.currentSegment &+= 1
            }
            self.paused = value
        }
    }

    func offerVideo(_ sampleBuffer: CMSampleBuffer) {
        offer { .video(sampleBuffer, segment: $0) }
    }

    func offerAudio(_ sampleBuffer: CMSampleBuffer) {
        offer { .audio(sampleBuffer, segment: $0) }
    }

    func stop() {
        writerQueue.async { [self] in
            guard !stopRequested else { return }
            self.accepting = false
            self.stopRequested = true
            self.startFinalizationWatchdog()
            self.drainQueue()
            self.beginFinalizationIfDrained()
        }
    }

    private func offer(_ makeItem: @escaping (UInt64) -> MediaWriteItem) {
        writerQueue.async { [weak self] in
            guard let self, self.accepting, !self.paused else { return }
            guard self.queuedSamples < self.maximumQueuedSamples else { return }
            self.queue.append(makeItem(self.currentSegment))
            self.queuedSamples += 1
            self.drainQueue()
        }
    }

    private func drainQueue() {
        guard !queue.isEmpty else { return }
        while let item = queue.first {
            if case .video(let sourceSample, let segment) = item {
                guard let input = videoInput else {
                    queue.removeFirst()
                    queuedSamples -= 1
                    continue
                }
                guard input.isReadyForMoreMediaData else { break }
                let sample = retimed(sourceSample, segment: segment)
                if !startedSession {
                    guard Self.isKeyFrame(sample) else {
                        queue.removeFirst()
                        queuedSamples -= 1
                        continue
                    }
                    ensureSessionStarted(with: sample)
                }
                if startedSession, input.append(sample) == false {
                    finalizationError = writer?.error ?? Self.appendError()
                    accepting = false
                    stopRequested = true
                    startFinalizationWatchdog()
                    queue.removeAll()
                    queuedSamples = 0
                    break
                }
                lastSourcePresentationTime = CMSampleBufferGetPresentationTimeStamp(sourceSample)
            } else if case .audio(let sourceSample, let segment) = item {
                guard let input = audioInput else {
                    queue.removeFirst()
                    queuedSamples -= 1
                    continue
                }
                guard startedSession else {
                    queue.removeFirst()
                    queuedSamples -= 1
                    continue
                }
                guard input.isReadyForMoreMediaData else { break }
                let sample = retimed(sourceSample, segment: segment)
                if input.append(sample) == false {
                    finalizationError = writer?.error ?? Self.appendError()
                    accepting = false
                    stopRequested = true
                    startFinalizationWatchdog()
                    queue.removeAll()
                    queuedSamples = 0
                    break
                }
                lastSourcePresentationTime = CMSampleBufferGetPresentationTimeStamp(sourceSample)
            }
            queue.removeFirst()
            queuedSamples -= 1
        }
        beginFinalizationIfDrained()
    }

    private func retimed(_ sample: CMSampleBuffer, segment: UInt64) -> CMSampleBuffer {
        let sourceTime = CMSampleBufferGetPresentationTimeStamp(sample)
        if segment > lastAdjustedSegment {
            if lastSourcePresentationTime.isValid, sourceTime.isValid {
                if CMTimeCompare(sourceTime, lastSourcePresentationTime) > 0 {
                    let elapsed = CMTimeSubtract(sourceTime, lastSourcePresentationTime)
                    let sampleDuration = CMSampleBufferGetDuration(sample)
                    let pauseGap = sampleDuration.isValid && CMTimeCompare(elapsed, sampleDuration) > 0
                        ? CMTimeSubtract(elapsed, sampleDuration)
                        : .zero
                    timestampOffset = CMTimeAdd(timestampOffset, pauseGap)
                    lastAdjustedSegment = segment
                }
            } else {
                lastAdjustedSegment = segment
            }
        }
        guard timestampOffset.isValid, CMTimeCompare(timestampOffset, .zero) > 0,
              let adjusted = Self.copy(sample, subtracting: timestampOffset) else {
            return sample
        }
        return adjusted
    }

    private static func copy(_ sample: CMSampleBuffer,
                             subtracting offset: CMTime) -> CMSampleBuffer? {
        var requiredEntries: CMItemCount = 0
        _ = CMSampleBufferGetSampleTimingInfoArray(
            sample,
            entryCount: 0,
            arrayToFill: nil,
            entriesNeededOut: &requiredEntries
        )
        guard requiredEntries > 0 else { return nil }
        var timing = [CMSampleTimingInfo](
            repeating: CMSampleTimingInfo(duration: .invalid,
                                          presentationTimeStamp: .invalid,
                                          decodeTimeStamp: .invalid),
            count: Int(requiredEntries)
        )
        let readStatus = timing.withUnsafeMutableBufferPointer { buffer in
            CMSampleBufferGetSampleTimingInfoArray(
                sample,
                entryCount: requiredEntries,
                arrayToFill: buffer.baseAddress,
                entriesNeededOut: &requiredEntries
            )
        }
        guard readStatus == noErr else { return nil }
        for index in timing.indices {
            if timing[index].presentationTimeStamp.isValid {
                timing[index].presentationTimeStamp = CMTimeSubtract(
                    timing[index].presentationTimeStamp, offset
                )
            }
            if timing[index].decodeTimeStamp.isValid {
                timing[index].decodeTimeStamp = CMTimeSubtract(
                    timing[index].decodeTimeStamp, offset
                )
            }
        }
        var copy: CMSampleBuffer?
        let status = timing.withUnsafeBufferPointer { buffer in
            CMSampleBufferCreateCopyWithNewTiming(
                allocator: kCFAllocatorDefault,
                sampleBuffer: sample,
                sampleTimingEntryCount: requiredEntries,
                sampleTimingArray: buffer.baseAddress!,
                sampleBufferOut: &copy
            )
        }
        return status == noErr ? copy : nil
    }

    private static func isKeyFrame(_ sampleBuffer: CMSampleBuffer) -> Bool {
        if let attachment = CMGetAttachment(
            sampleBuffer,
            key: kCMSampleAttachmentKey_NotSync,
            attachmentModeOut: nil
        ) as? NSNumber {
            return !attachment.boolValue
        }
        return true
    }

    private func ensureSessionStarted(with videoSample: CMSampleBuffer) {
        guard !startedSession, let writer else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(videoSample)
        if time.isValid {
            startTime = time
            writer.startSession(atSourceTime: time)
            startedSession = true
        }
    }

    private func startFinalizationWatchdog() {
        guard finalizationWatchdog == nil else { return }
        let watchdog = DispatchSource.makeTimerSource(queue: writerQueue)
        watchdog.schedule(deadline: .now() + .seconds(30))
        watchdog.setEventHandler { [self] in
            self.writer?.cancelWriting()
            self.complete(error: NSError(
                domain: "MasterMediaCapture",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey:
                    "Media finalization timed out. The file may be incomplete."]
            ))
        }
        finalizationWatchdog = watchdog
        watchdog.resume()
    }

    private func beginFinalizationIfDrained() {
        guard stopRequested, !finishStarted else { return }
        guard queue.isEmpty else {
            guard drainTimer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: writerQueue)
            timer.schedule(deadline: .now() + .milliseconds(50),
                           repeating: .milliseconds(50))
            timer.setEventHandler { [weak self] in
                guard let self else { return }
                self.drainQueue()
                if self.queue.isEmpty {
                    self.drainTimer?.cancel()
                    self.drainTimer = nil
                    self.beginFinalizationIfDrained()
                }
            }
            drainTimer = timer
            timer.resume()
            return
        }
        finishStarted = true
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        guard let writer else {
            complete(error: finalizationError ?? Self.appendError())
            return
        }
        writer.finishWriting { [self] in
            self.writerQueue.async {
                let error = self.finalizationError
                    ?? (writer.status == .completed
                        ? nil
                        : writer.error ?? Self.appendError())
                self.complete(error: error)
            }
        }
    }

    private func complete(error: Error?) {
        guard !finishCompleted else { return }
        finishCompleted = true
        finalizationWatchdog?.setEventHandler {}
        finalizationWatchdog?.cancel()
        finalizationWatchdog = nil
        drainTimer?.cancel()
        drainTimer = nil
        onFinished?(url, error)
        onFinished = nil
    }

    private static func appendError() -> NSError {
        NSError(domain: "MasterMediaCapture", code: 5,
                userInfo: [NSLocalizedDescriptionKey:
                    "The media writer could not append a sample."])
    }
}

final class MasterMediaCaptureManager: ObservableObject {
    static let maxClipDurationSeconds: TimeInterval = 60 * 60
    private static let minimumFreeBytes: Int64 = 512 * 1024 * 1024
    private static let dailyRecordingUsagePrefix = "com.masterswitcher.recording-seconds."
    static let storageWarningThresholdBytes: Int64 = 5 * 1024 * 1024 * 1024

    @Published private(set) var recordingStatus: MasterMediaCaptureStatus = .idle
    @Published private(set) var clipStatus: MasterMediaCaptureStatus = .idle
    @Published private(set) var recordingElapsedSeconds: TimeInterval = 0
    @Published private(set) var clipElapsedSeconds: TimeInterval = 0
    @Published private(set) var errorMessage: String?
    @Published private(set) var availableStorageBytes: Int64?
    @Published private(set) var storageWarning: String?
    @Published private(set) var dailyRecordingSecondsUsed = 0
    @Published private(set) var dailyRecordingSecondsRemaining: Int?
    @Published private(set) var library = MasterMediaLibrary()
    let catalogManager = MediaCatalogManager()
    var dailyRecordingLimitProvider: () -> Int? = { 600 }
    private var videoWidth = 1920
    private var videoHeight = 1080
    private var frameRate = 30

    private var recordingWriter: MediaWriterSession?
    private var clipWriter: MediaWriterSession?
    private var recordingSessionID: UUID?
    private var clipSessionID: UUID?
    private var recordingTimer: Timer?
    private var clipTimer: Timer?
    private var storageMonitorTimer: Timer?
    private var lifecycleObserver: NSObjectProtocol?
    private var foregroundObserver: NSObjectProtocol?

    init() {
        lifecycleObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.stopAll()
        }
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshStorageStatus()
        }
        refreshStorageStatus()
        refreshDailyRecordingUsage()
        storageMonitorTimer = Timer.scheduledTimer(withTimeInterval: 30,
                                                   repeats: true) { [weak self] _ in
            self?.refreshStorageStatus()
        }
    }

    deinit {
        if let lifecycleObserver {
            NotificationCenter.default.removeObserver(lifecycleObserver)
        }
        if let foregroundObserver {
            NotificationCenter.default.removeObserver(foregroundObserver)
        }
        storageMonitorTimer?.invalidate()
        stopAll()
    }

    var isRecording: Bool { recordingStatus == .recording || recordingStatus == .paused }
    var isClipRecording: Bool { clipStatus == .recording || clipStatus == .paused }

    func setVideoConfiguration(width: Int, height: Int, frameRate: Int) {
        guard (width == 1280 && height == 720) || (width == 1920 && height == 1080),
              (24...30).contains(frameRate) else {
            errorMessage = "Recording output supports 720p or 1080p at 24–30 fps."
            return
        }
        self.videoWidth = width
        self.videoHeight = height
        self.frameRate = frameRate
    }

    func startRecording() {
        guard recordingWriter == nil, recordingSessionID == nil else { return }
        refreshDailyRecordingUsage()
        if let limit = normalizedDailyRecordingLimit,
           dailyRecordingSecondsUsed >= limit {
            errorMessage = "The daily recording limit has been reached."
            recordingStatus = .failed
            return
        }
        guard hasStorageReserve() else {
            errorMessage = "At least 512 MiB of free storage is required."
            recordingStatus = .failed
            return
        }
        recordingStatus = .initializing
        let sessionID = UUID()
        recordingSessionID = sessionID
        startWriter(kind: .recording, sessionID: sessionID) { [weak self] writer in
            guard let self, self.recordingSessionID == sessionID else {
                writer.stop()
                return
            }
            self.recordingWriter = writer
            self.recordingStatus = .recording
            self.startRecordingTimer()
        }
    }

    func stopRecording() {
        if recordingStatus == .initializing {
            recordingSessionID = nil
            recordingStatus = .idle
            return
        }
        guard let writer = recordingWriter else { return }
        recordingStatus = .finalizing
        recordingTimer?.invalidate()
        recordingTimer = nil
        writer.stop()
    }

    func setRecordingPaused(_ paused: Bool) {
        guard let writer = recordingWriter else { return }
        writer.setPaused(paused)
        recordingStatus = paused ? .paused : .recording
    }

    func startClip() {
        guard clipWriter == nil, clipSessionID == nil else { return }
        guard hasStorageReserve() else {
            errorMessage = "At least 512 MiB of free storage is required."
            clipStatus = .failed
            return
        }
        clipStatus = .initializing
        let sessionID = UUID()
        clipSessionID = sessionID
        startWriter(kind: .clip, sessionID: sessionID) { [weak self] writer in
            guard let self, self.clipSessionID == sessionID else {
                writer.stop()
                return
            }
            self.clipWriter = writer
            self.clipStatus = .recording
            self.startClipTimer()
        }
    }

    func stopClip() {
        if clipStatus == .initializing {
            clipSessionID = nil
            clipStatus = .idle
            return
        }
        guard let writer = clipWriter else { return }
        clipStatus = .finalizing
        clipTimer?.invalidate()
        clipTimer = nil
        writer.stop()
    }

    func setClipPaused(_ paused: Bool) {
        guard let writer = clipWriter else { return }
        writer.setPaused(paused)
        clipStatus = paused ? .paused : .recording
    }

    func offerVideo(_ sample: CMSampleBuffer) {
        recordingWriter?.offerVideo(sample)
        clipWriter?.offerVideo(sample)
    }

    func offerAudio(_ sample: CMSampleBuffer) {
        recordingWriter?.offerAudio(sample)
        clipWriter?.offerAudio(sample)
    }

    func stopAll() {
        if recordingStatus == .initializing {
            recordingSessionID = nil
            recordingStatus = .idle
        }
        if clipStatus == .initializing {
            clipSessionID = nil
            clipStatus = .idle
        }
        stopRecordingIfActive()
        stopClipIfActive()
    }

    func delete(_ item: MasterMediaItem) {
        guard library.delete(item) else { return }
        if let entry = catalogManager.entry(for: item.url) {
            catalogManager.delete(entry)
        }
        catalogManager.refresh()
    }

    func rename(_ item: MasterMediaItem, displayName: String) {
        let cleaned = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty,
              cleaned.count <= 120,
              !cleaned.contains("/"),
              !cleaned.contains("\\"),
              cleaned != ".",
              cleaned != ".." else {
            errorMessage = "The media name is invalid."
            return
        }
        let destination = item.url.deletingLastPathComponent()
            .appendingPathComponent(cleaned + ".mp4")
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                throw NSError(domain: "MasterMediaCapture", code: 3,
                              userInfo: [NSLocalizedDescriptionKey:
                                "A file with that name already exists."])
            }
            try FileManager.default.moveItem(at: item.url, to: destination)
            do {
                try catalogManager.rename(from: item.url,
                                          to: destination,
                                          displayName: cleaned)
            } catch {
                try? FileManager.default.moveItem(at: destination, to: item.url)
                throw error
            }
            library.refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startWriter(kind: MasterMediaCaptureKind,
                             sessionID: UUID,
                             completion: @escaping (MediaWriterSession) -> Void) {
        let directory = kind == .recording
            ? library.rootURL.appendingPathComponent("Recordings", isDirectory: true)
            : library.rootURL.appendingPathComponent("Clips", isDirectory: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let filename = "\(kind == .recording ? "Recording" : "Clip")-\(formatter.string(from: Date()))-\(UUID().uuidString.prefix(8)).mp4"
        let url = directory.appendingPathComponent(filename)
        catalogManager.register(
            MasterMediaItem(id: UUID(), kind: kind, url: url,
                            createdAt: Date(), fileSizeBytes: 0),
            status: .writing
        )

        let writer = MediaWriterSession(
            kind: kind,
            url: url,
            videoWidth: videoWidth,
            videoHeight: videoHeight,
            frameRate: frameRate
        ) { [weak self] finishedURL, error in
            DispatchQueue.main.async {
                guard let self else { return }
                let isCurrentSession = kind == .recording
                    ? self.recordingSessionID == sessionID
                    : self.clipSessionID == sessionID
                if let error {
                    self.catalogManager.markFailed(at: finishedURL)
                    self.library.refresh()
                    if isCurrentSession {
                        self.errorMessage = error.localizedDescription
                        if kind == .recording {
                            self.recordingStatus = .failed
                            self.recordingWriter = nil
                            self.recordingSessionID = nil
                        } else {
                            self.clipStatus = .failed
                            self.clipWriter = nil
                            self.clipSessionID = nil
                        }
                    }
                } else {
                    let values = try? finishedURL.resourceValues(forKeys: [.fileSizeKey])
                    let item = MasterMediaItem(
                        id: UUID(),
                        kind: kind,
                        url: finishedURL,
                        createdAt: Date(),
                        fileSizeBytes: Int64(values?.fileSize ?? 0)
                    )
                    if item.fileSizeBytes > 100 {
                        self.catalogManager.markFinalized(at: finishedURL)
                        self.library.refresh()
                        guard isCurrentSession else { return }
                        if kind == .recording {
                            self.recordingStatus = .idle
                            self.recordingElapsedSeconds = 0
                            self.recordingWriter = nil
                            self.recordingSessionID = nil
                        } else {
                            self.clipStatus = .idle
                            self.clipElapsedSeconds = 0
                            self.clipWriter = nil
                            self.clipSessionID = nil
                        }
                    } else {
                        try? FileManager.default.removeItem(at: finishedURL)
                        self.catalogManager.markFailed(at: finishedURL)
                        self.library.refresh()
                        if isCurrentSession {
                            self.errorMessage = "The media file could not be validated."
                            if kind == .recording {
                                self.recordingStatus = .failed
                                self.recordingElapsedSeconds = 0
                                self.recordingWriter = nil
                                self.recordingSessionID = nil
                            } else {
                                self.clipStatus = .failed
                                self.clipElapsedSeconds = 0
                                self.clipWriter = nil
                                self.clipSessionID = nil
                            }
                        }
                    }
                }
            }
        }

        DispatchQueue.global(qos: .utility).async {
            do {
                try writer.start()
                DispatchQueue.main.async {
                    completion(writer)
                }
            } catch {
                DispatchQueue.main.async {
                    self.catalogManager.markFailed(at: url)
                    self.library.refresh()
                    if kind == .recording {
                        if self.recordingSessionID == sessionID {
                            self.errorMessage = error.localizedDescription
                            self.recordingStatus = .failed
                            self.recordingSessionID = nil
                        }
                    } else {
                        if self.clipSessionID == sessionID {
                            self.errorMessage = error.localizedDescription
                            self.clipStatus = .failed
                            self.clipSessionID = nil
                        }
                    }
                }
            }
        }
    }

    private func startRecordingTimer() {
        recordingElapsedSeconds = 0
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.recordingStatus == .recording else { return }
            self.recordingElapsedSeconds += 1
            self.dailyRecordingSecondsUsed = self.incrementDailyRecordingUsage()
            self.updateDailyRecordingSecondsRemaining()
            if let limit = self.normalizedDailyRecordingLimit,
               self.dailyRecordingSecondsUsed >= limit {
                self.errorMessage = "The daily recording limit has been reached."
                self.stopRecording()
            }
        }
    }

    private func startClipTimer() {
        clipElapsedSeconds = 0
        clipTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.clipStatus == .recording else { return }
            self.clipElapsedSeconds += 1
            if self.clipElapsedSeconds >= Self.maxClipDurationSeconds {
                self.stopClip()
            }
        }
    }

    private func stopRecordingIfActive() {
        guard recordingStatus == .recording || recordingStatus == .paused
                || recordingStatus == .initializing else { return }
        stopRecording()
    }

    private func stopClipIfActive() {
        guard clipStatus == .recording || clipStatus == .paused
                || clipStatus == .initializing else { return }
        stopClip()
    }

    private func hasStorageReserve() -> Bool {
        refreshStorageStatus()
        guard let availableStorageBytes else { return false }
        return availableStorageBytes >= Self.minimumFreeBytes
    }

    private var normalizedDailyRecordingLimit: Int? {
        dailyRecordingLimitProvider().map { max(0, $0) }
    }

    private func refreshDailyRecordingUsage() {
        dailyRecordingSecondsUsed = readDailyRecordingUsage()
        updateDailyRecordingSecondsRemaining()
    }

    private func updateDailyRecordingSecondsRemaining() {
        guard let limit = normalizedDailyRecordingLimit else {
            dailyRecordingSecondsRemaining = nil
            return
        }
        dailyRecordingSecondsRemaining = max(0, limit - dailyRecordingSecondsUsed)
    }

    private func readDailyRecordingUsage() -> Int {
        UserDefaults.standard.integer(forKey: Self.dailyRecordingUsageKey(for: Date()))
    }

    private func incrementDailyRecordingUsage() -> Int {
        let key = Self.dailyRecordingUsageKey(for: Date())
        let seconds = UserDefaults.standard.integer(forKey: key) + 1
        UserDefaults.standard.set(seconds, forKey: key)
        return seconds
    }

    private static func dailyRecordingUsageKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar.autoupdatingCurrent
        formatter.timeZone = TimeZone.autoupdatingCurrent
        formatter.dateFormat = "yyyyMMdd"
        return dailyRecordingUsagePrefix + formatter.string(from: date)
    }

    func refreshStorageStatus() {
        do {
            let values = try library.rootURL.resourceValues(
                forKeys: [.volumeAvailableCapacityForImportantUsageKey]
            )
            guard let available = values.volumeAvailableCapacityForImportantUsage else {
                availableStorageBytes = nil
                storageWarning = "Unable to determine available storage."
                return
            }
            availableStorageBytes = available
            if available < Self.minimumFreeBytes {
                storageWarning = "Storage is critically low (under 512 MiB); new captures are blocked."
                if isRecording || isClipRecording
                    || recordingStatus == .initializing
                    || clipStatus == .initializing {
                    stopAll()
                }
            } else if available < Self.storageWarningThresholdBytes {
                storageWarning = "Storage is low: \(ByteCountFormatter.string(fromByteCount: available, countStyle: .file)) remaining."
            } else {
                storageWarning = nil
            }
        } catch {
            availableStorageBytes = nil
            storageWarning = "Unable to check available storage: \(error.localizedDescription)"
        }
    }

    func refreshDailyRecordingEntitlement() {
        refreshDailyRecordingUsage()
    }
}
