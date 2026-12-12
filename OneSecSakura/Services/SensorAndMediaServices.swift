import AVFoundation
import Combine
import CoreLocation
import CoreMotion
import CoreVideo
import Foundation
import SharedKit
import UIKit
import Vision

#if canImport(CoreHaptics)
import CoreHaptics
#endif
#if canImport(CoreML)
import CoreML
#endif
#if canImport(CoreNFC)
import CoreNFC
#endif

// MARK: - 1. AudioBreathingCoachService

public enum BreathingPhase: String, CaseIterable, Sendable {
    case inhale
    case holdAfterInhale
    case exhale
    case holdAfterExhale

    public var promptKey: String {
        switch self {
        case .inhale: return "breathing.phase.inhale"
        case .holdAfterInhale: return "breathing.phase.hold"
        case .exhale: return "breathing.phase.exhale"
        case .holdAfterExhale: return "breathing.phase.rest"
        }
    }

    public var defaultPrompt: String {
        switch self {
        case .inhale: return "Breathe in deeply"
        case .holdAfterInhale: return "Hold"
        case .exhale: return "Breathe out slowly"
        case .holdAfterExhale: return "Rest"
        }
    }

    public var localizedPrompt: String {
        L10n.tr(promptKey, defaultValue: defaultPrompt)
    }
}

private final class BreathingAudioRenderState: @unchecked Sendable {
    private let lock = NSLock()
    private var sampleRate: Double = 44_100
    private var phaseAngle: Double = 0
    private var chimeAngle: Double = 0
    private var baseFrequency: Double = 220
    private var targetGain: Double = 0
    private var currentGain: Double = 0
    private var chimeEnvelope: Double = 0
    private var isMuted: Bool = false

    func configure(sampleRate: Double) {
        lock.lock()
        self.sampleRate = max(8_000, sampleRate)
        lock.unlock()
    }

    func update(frequency: Double, gain: Double, muted: Bool, triggerChime: Bool = false) {
        lock.lock()
        self.baseFrequency = frequency
        self.targetGain = muted ? 0 : gain
        self.isMuted = muted
        if triggerChime && !muted {
            self.chimeEnvelope = 0.25
            self.chimeAngle = 0
        }
        lock.unlock()
    }

    func reset() {
        lock.lock()
        targetGain = 0
        currentGain = 0
        chimeEnvelope = 0
        phaseAngle = 0
        chimeAngle = 0
        lock.unlock()
    }

    func render(frameCount: Int, output: UnsafeMutableBufferPointer<Float>) {
        lock.lock()
        let sr = sampleRate
        var angle = phaseAngle
        var cAngle = chimeAngle
        let freq = baseFrequency
        let tGain = isMuted ? 0 : targetGain
        var cGain = currentGain
        var chime = chimeEnvelope
        lock.unlock()

        let twoPi = 2.0 * Double.pi
        let angleStep = twoPi * freq / sr
        let harmonicStep = twoPi * (freq * 1.5) / sr
        let chimeStep = twoPi * 528.0 / sr

        for frame in 0..<frameCount {
            cGain += (tGain - cGain) * 0.0025
            let fundamental = sin(angle)
            let warmHarmonic = 0.28 * sin(angle * 1.5)
            let chimeTone = chime * sin(cAngle)

            let sample = Float((fundamental + warmHarmonic) * cGain + chimeTone)
            output[frame] = max(-0.85, min(0.85, sample))

            angle += angleStep
            if angle >= twoPi { angle -= twoPi }
            _ = harmonicStep
            cAngle += chimeStep
            if cAngle >= twoPi { cAngle -= twoPi }
            chime *= 0.9996
        }

        lock.lock()
        phaseAngle = angle
        chimeAngle = cAngle
        currentGain = cGain
        chimeEnvelope = chime
        lock.unlock()
    }
}

@MainActor
public final class AudioBreathingCoachService: NSObject, ObservableObject {
    @Published public private(set) var isPlaying: Bool = false
    @Published public private(set) var currentPattern: GuidedBreathingPattern = .boxBreathing
    @Published public private(set) var currentPhase: BreathingPhase = .inhale
    @Published public private(set) var phaseProgress: Double = 0
    @Published public private(set) var elapsedSeconds: TimeInterval = 0
    @Published public private(set) var totalDurationSeconds: TimeInterval = 60
    @Published public var isMuted: Bool = false {
        didSet {
            renderState.update(
                frequency: frequency(for: currentPhase),
                gain: isPlaying ? 0.12 : 0,
                muted: isMuted
            )
            if isMuted {
                synthesizer.stopSpeaking(at: .immediate)
            }
        }
    }

    private let renderState = BreathingAudioRenderState()
    private let synthesizer = AVSpeechSynthesizer()
    private var audioEngine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var timer: Timer?
    private var phaseElapsed: TimeInterval = 0
    private var voiceGuidanceEnabled: Bool = true
    private var toneEnabled: Bool = true

    public override init() {
        super.init()
    }

    public func start(
        pattern: GuidedBreathingPattern,
        totalDuration: TimeInterval? = nil,
        voiceGuidance: Bool = true,
        toneGuidance: Bool = true
    ) {
        stop()

        currentPattern = pattern
        totalDurationSeconds = max(6, totalDuration ?? pattern.defaultDurationSeconds)
        elapsedSeconds = 0
        phaseElapsed = 0
        currentPhase = .inhale
        phaseProgress = 0
        voiceGuidanceEnabled = voiceGuidance
        toneEnabled = toneGuidance
        isPlaying = true

        if toneGuidance {
            startToneEngineIfNeeded()
        }

        enterPhase(.inhale, speakPrompt: voiceGuidance)

        let startTimestamp = Date()
        var lastTick = startTimestamp
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isPlaying else { return }
                let now = Date()
                let delta = now.timeIntervalSince(lastTick)
                lastTick = now
                self.advance(by: delta)
            }
        }
    }

    public func pause() {
        guard isPlaying else { return }
        isPlaying = false
        timer?.invalidate()
        timer = nil
        renderState.update(frequency: frequency(for: currentPhase), gain: 0, muted: isMuted)
        synthesizer.pauseSpeaking(at: .word)
    }

    public func resume() {
        guard !isPlaying else { return }
        isPlaying = true
        synthesizer.continueSpeaking()
        if toneEnabled {
            startToneEngineIfNeeded()
            renderState.update(frequency: frequency(for: currentPhase), gain: 0.12, muted: isMuted)
        }
        var lastTick = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isPlaying else { return }
                let now = Date()
                let delta = now.timeIntervalSince(lastTick)
                lastTick = now
                self.advance(by: delta)
            }
        }
    }

    public func stop() {
        isPlaying = false
        timer?.invalidate()
        timer = nil
        synthesizer.stopSpeaking(at: .immediate)
        renderState.reset()
        audioEngine?.stop()
        audioEngine = nil
        sourceNode = nil
        phaseProgress = 0
    }

    public func playCompletionChime() {
        guard !isMuted else { return }
        startToneEngineIfNeeded()
        renderState.update(frequency: 528, gain: 0.06, muted: false, triggerChime: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, !self.isPlaying else { return }
            self.stop()
        }
    }

    // MARK: - Private Cycle Logic

    private func advance(by delta: TimeInterval) {
        elapsedSeconds += delta
        if elapsedSeconds >= totalDurationSeconds {
            playCompletionChime()
            stop()
            return
        }

        let phaseDuration = max(0.2, duration(for: currentPhase, pattern: currentPattern))
        phaseElapsed += delta

        if phaseElapsed >= phaseDuration {
            phaseElapsed = 0
            let next = nextNonZeroPhase(after: currentPhase, pattern: currentPattern)
            enterPhase(next, speakPrompt: voiceGuidanceEnabled)
        } else {
            phaseProgress = min(1, max(0, phaseElapsed / phaseDuration))
            if toneEnabled {
                let swellGain: Double
                switch currentPhase {
                case .inhale:
                    swellGain = 0.05 + 0.11 * phaseProgress
                case .holdAfterInhale:
                    swellGain = 0.16
                case .exhale:
                    swellGain = 0.16 - 0.11 * phaseProgress
                case .holdAfterExhale:
                    swellGain = 0.05
                }
                renderState.update(frequency: frequency(for: currentPhase), gain: swellGain, muted: isMuted)
            }
        }
    }

    private func enterPhase(_ phase: BreathingPhase, speakPrompt: Bool) {
        currentPhase = phase
        phaseProgress = 0
        if toneEnabled {
            renderState.update(frequency: frequency(for: phase), gain: 0.10, muted: isMuted, triggerChime: true)
        }
        if speakPrompt && !isMuted {
            speak(phasePrompt(for: phase, pattern: currentPattern))
        }
    }

    private func phasePrompt(for phase: BreathingPhase, pattern: GuidedBreathingPattern) -> String {
        if pattern == .cyclicSigh && phase == .inhale {
            return L10n.tr("breathing.phase.cyclic_double_inhale", defaultValue: "Take a deep breath in, then top it off")
        }
        if pattern == .audibleSigh && phase == .exhale {
            return L10n.tr("breathing.phase.audible_sigh", defaultValue: "Sigh it out audibly")
        }
        return phase.localizedPrompt
    }

    private func duration(for phase: BreathingPhase, pattern: GuidedBreathingPattern) -> Double {
        let timings = pattern.cycleTimings
        switch phase {
        case .inhale: return timings.inhale
        case .holdAfterInhale: return timings.holdAfterInhale
        case .exhale: return timings.exhale
        case .holdAfterExhale: return timings.holdAfterExhale
        }
    }

    private func nextNonZeroPhase(after phase: BreathingPhase, pattern: GuidedBreathingPattern) -> BreathingPhase {
        let order: [BreathingPhase] = [.inhale, .holdAfterInhale, .exhale, .holdAfterExhale]
        guard let currentIndex = order.firstIndex(of: phase) else { return .inhale }
        for offset in 1...order.count {
            let candidate = order[(currentIndex + offset) % order.count]
            if duration(for: candidate, pattern: pattern) > 0.05 {
                return candidate
            }
        }
        return .inhale
    }

    private func frequency(for phase: BreathingPhase) -> Double {
        switch phase {
        case .inhale: return 261.63
        case .holdAfterInhale: return 293.66
        case .exhale: return 220.00
        case .holdAfterExhale: return 196.00
        }
    }

    private func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .word)
        let utterance = AVSpeechUtterance(string: text)
        let langCode = L10n.currentLanguage == .vietnamese ? "vi-VN" : "en-US"
        utterance.voice = AVSpeechSynthesisVoice(language: langCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.88
        utterance.pitchMultiplier = 0.96
        utterance.volume = 0.75
        synthesizer.speak(utterance)
    }

    private func startToneEngineIfNeeded() {
        guard audioEngine == nil else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        let engine = AVAudioEngine()
        let format = engine.outputNode.inputFormat(forBus: 0)
        let sampleRate = format.sampleRate > 0 ? format.sampleRate : 44_100
        renderState.configure(sampleRate: sampleRate)

        let state = renderState
        let node = AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let firstBuffer = ablPointer.first,
                  let mData = firstBuffer.mData else {
                return noErr
            }
            let samples = mData.assumingMemoryBound(to: Float.self)
            let bufferPointer = UnsafeMutableBufferPointer(start: samples, count: Int(frameCount))
            state.render(frameCount: Int(frameCount), output: bufferPointer)

            for index in 1..<ablPointer.count {
                if let channelData = ablPointer[index].mData?.assumingMemoryBound(to: Float.self) {
                    channelData.update(from: samples, count: Int(frameCount))
                }
            }
            return noErr
        }

        let monoOrOutputFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: format.channelCount > 0 ? format.channelCount : 2)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: monoOrOutputFormat)

        do {
            try engine.start()
            self.audioEngine = engine
            self.sourceNode = node
        } catch {
            self.audioEngine = nil
            self.sourceNode = nil
        }
    }
}

// MARK: - 2. HapticFeedbackService

@MainActor
public final class HapticFeedbackService: ObservableObject {
    @Published public private(set) var supportsCoreHaptics: Bool = false

    #if canImport(CoreHaptics)
    private var hapticEngine: CHHapticEngine?
    #endif
    private let softGenerator = UIImpactFeedbackGenerator(style: .soft)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let rigidGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private let notificationGenerator = UINotificationFeedbackGenerator()

    public init() {
        #if canImport(CoreHaptics)
        supportsCoreHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        if supportsCoreHaptics {
            prepareCoreHaptics()
        }
        #endif
    }

    public func prepare() {
        softGenerator.prepare()
        mediumGenerator.prepare()
        rigidGenerator.prepare()
        notificationGenerator.prepare()
    }

    public func playTick(style: HapticFeedbackStyle) {
        switch style {
        case .disabled:
            return
        case .soft:
            softGenerator.impactOccurred(intensity: 0.65)
        case .sharp:
            rigidGenerator.impactOccurred(intensity: 0.95)
        }
    }

    public func playSuccess(style: HapticFeedbackStyle = .soft) {
        guard style != .disabled else { return }
        notificationGenerator.notificationOccurred(.success)
    }

    public func playWarning(style: HapticFeedbackStyle = .sharp) {
        guard style != .disabled else { return }
        notificationGenerator.notificationOccurred(.warning)
    }

    public func playBreathingPulse(
        style: HapticFeedbackStyle,
        phase: BreathingPhase,
        duration: TimeInterval
    ) {
        guard style != .disabled else { return }

        #if canImport(CoreHaptics)
        if supportsCoreHaptics, let engine = hapticEngine {
            do {
                try engine.start()
                let clampedDuration = max(0.3, min(10.0, duration))
                let sharpnessValue: Float = style == .sharp ? 0.75 : 0.25
                let startIntensity: Float = phase == .inhale ? 0.2 : (phase == .exhale ? 0.7 : 0.35)
                let endIntensity: Float = phase == .inhale ? 0.8 : (phase == .exhale ? 0.15 : 0.35)

                let continuous = CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: startIntensity),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpnessValue)
                    ],
                    relativeTime: 0,
                    duration: clampedDuration
                )

                let curve = CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: [
                        .init(relativeTime: 0, value: startIntensity),
                        .init(relativeTime: clampedDuration, value: endIntensity)
                    ],
                    relativeTime: 0
                )

                let pattern = try CHHapticPattern(events: [continuous], parameterCurves: [curve])
                let player = try engine.makePlayer(with: pattern)
                try player.start(atTime: CHHapticTimeImmediate)
                return
            } catch {
                // Fall back to UIImpactFeedbackGenerator below
            }
        }
        #endif

        switch style {
        case .soft:
            softGenerator.impactOccurred(intensity: phase == .inhale ? 0.8 : 0.45)
        case .sharp:
            mediumGenerator.impactOccurred(intensity: phase == .inhale ? 1.0 : 0.7)
        case .disabled:
            break
        }
    }

    private func prepareCoreHaptics() {
        #if canImport(CoreHaptics)
        do {
            let engine = try CHHapticEngine()
            engine.resetHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    try? self?.hapticEngine?.start()
                }
            }
            try engine.start()
            hapticEngine = engine
        } catch {
            supportsCoreHaptics = false
        }
        #endif
    }
}

// MARK: - 3. CoreMotionRotateService

@MainActor
public final class CoreMotionRotateService: ObservableObject {
    @Published public private(set) var isMonitoring: Bool = false
    @Published public private(set) var completedRotations: Int = 0
    @Published public private(set) var targetRotations: Int = 3
    @Published public private(set) var currentRotationProgress: Double = 0
    @Published public private(set) var overallProgress: Double = 0
    @Published public private(set) var rollRadians: Double = 0
    @Published public private(set) var pitchRadians: Double = 0
    @Published public private(set) var yawRadians: Double = 0
    @Published public private(set) var isCompleted: Bool = false
    @Published public private(set) var isDeviceMotionAvailable: Bool = false

    private let motionManager = CMMotionManager()
    private var accumulatedRadians: Double = 0
    private var lastSampleTimestamp: TimeInterval?
    private let radiansPerRotation: Double = 5.4 // Slightly forgiving full rotation (~310 deg)

    public init() {
        self.isDeviceMotionAvailable = motionManager.isDeviceMotionAvailable
    }

    public func start(targetRotations: Int = 3) {
        stop()
        self.targetRotations = max(1, targetRotations)
        self.completedRotations = 0
        self.accumulatedRadians = 0
        self.currentRotationProgress = 0
        self.overallProgress = 0
        self.isCompleted = false
        self.lastSampleTimestamp = nil
        self.isMonitoring = true

        guard motionManager.isDeviceMotionAvailable else {
            return
        }

        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            Task { @MainActor [weak self] in
                self?.process(motion: motion)
            }
        }
    }

    public func stop() {
        motionManager.stopDeviceMotionUpdates()
        isMonitoring = false
        lastSampleTimestamp = nil
    }

    public func reset() {
        completedRotations = 0
        accumulatedRadians = 0
        currentRotationProgress = 0
        overallProgress = 0
        isCompleted = false
    }

    /// Manual step for Simulator / Accessibility / UI testing.
    public func simulateRotationStep() {
        guard !isCompleted else { return }
        completedRotations += 1
        accumulatedRadians = Double(completedRotations) * radiansPerRotation
        updateProgress()
    }

    private func process(motion: CMDeviceMotion) {
        guard isMonitoring, !isCompleted else { return }

        rollRadians = motion.attitude.roll
        pitchRadians = motion.attitude.pitch
        yawRadians = motion.attitude.yaw

        let timestamp = motion.timestamp
        defer { lastSampleTimestamp = timestamp }
        guard let previous = lastSampleTimestamp else { return }

        let dt = max(0, min(0.2, timestamp - previous))
        let rate = motion.rotationRate
        let dominantMagnitude = max(abs(rate.x), max(abs(rate.y), abs(rate.z)))

        // Ignore tiny hand micro-tremors (< 0.35 rad/s)
        guard dominantMagnitude > 0.35 else { return }

        accumulatedRadians += dominantMagnitude * dt
        let newlyCompleted = Int(accumulatedRadians / radiansPerRotation)
        if newlyCompleted > completedRotations {
            completedRotations = min(targetRotations, newlyCompleted)
        }
        updateProgress()
    }

    private func updateProgress() {
        let remainder = accumulatedRadians.truncatingRemainder(dividingBy: radiansPerRotation)
        currentRotationProgress = isCompleted ? 1 : min(1, max(0, remainder / radiansPerRotation))
        overallProgress = min(1, Double(completedRotations) / Double(max(1, targetRotations)))
        if completedRotations >= targetRotations {
            isCompleted = true
            overallProgress = 1
            currentRotationProgress = 1
            stop()
        }
    }
}

// MARK: - 4. FrontCameraMirrorService

@MainActor
public final class FrontCameraMirrorService: ObservableObject {
    @Published public private(set) var authorizationStatus: AVAuthorizationStatus = .notDetermined
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var isFrontCameraAvailable: Bool = false
    @Published public private(set) var errorMessage: String?

    public let captureSession = AVCaptureSession()
    public lazy var previewLayer: AVCaptureVideoPreviewLayer = {
        let layer = AVCaptureVideoPreviewLayer(session: captureSession)
        layer.videoGravity = .resizeAspectFill
        return layer
    }()

    private let sessionQueue = DispatchQueue(label: "wtf.onesecsakura.mirrorCameraQueue")
    private var isConfigured = false

    public init() {
        refreshAuthorizationStatus()
        isFrontCameraAvailable = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
    }

    public func refreshAuthorizationStatus() {
        authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    }

    @discardableResult
    public func requestCameraAccess() async -> Bool {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        refreshAuthorizationStatus()
        return granted
    }

    public func startSession() async {
        errorMessage = nil
        refreshAuthorizationStatus()
        if authorizationStatus == .notDetermined {
            _ = await requestCameraAccess()
        }
        guard authorizationStatus == .authorized else {
            errorMessage = L10n.tr("mirror.camera_permission_denied", defaultValue: "Camera access is required for the Mirror exercise.")
            return
        }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            isFrontCameraAvailable = false
            errorMessage = L10n.tr("mirror.camera_unavailable", defaultValue: "Front camera unavailable in this environment.")
            return
        }
        isFrontCameraAvailable = true

        let session = captureSession
        let alreadyConfigured = isConfigured
        let configuredOK: Bool = await withCheckedContinuation { continuation in
            sessionQueue.async {
                if !alreadyConfigured {
                    session.beginConfiguration()
                    session.sessionPreset = .high
                    // Prevent interrupting background audio / PiP (matches v6.1.1+ fix)
                    session.automaticallyConfiguresApplicationAudioSession = false

                    for existing in session.inputs {
                        session.removeInput(existing)
                    }
                    do {
                        let input = try AVCaptureDeviceInput(device: device)
                        if session.canAddInput(input) {
                            session.addInput(input)
                        }
                        session.commitConfiguration()
                    } catch {
                        session.commitConfiguration()
                        continuation.resume(returning: false)
                        return
                    }
                }
                if !session.isRunning {
                    session.startRunning()
                }
                continuation.resume(returning: true)
            }
        }

        if configuredOK {
            isConfigured = true
            isRunning = true
            updatePreviewOrientation()
        } else {
            errorMessage = "Unable to configure front camera input."
        }
    }

    public func stopSession() {
        let session = captureSession
        sessionQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
        isRunning = false
    }

    public func updatePreviewOrientation(interfaceOrientation: UIInterfaceOrientation? = nil) {
        guard let connection = previewLayer.connection else { return }
        let orientation = interfaceOrientation ?? .portrait

        if #available(iOS 17.0, *) {
            let angle: CGFloat
            switch orientation {
            case .landscapeLeft: angle = 180
            case .landscapeRight: angle = 0
            case .portraitUpsideDown: angle = 270
            default: angle = 90
            }
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else {
            let videoOrientation: AVCaptureVideoOrientation
            switch orientation {
            case .landscapeLeft: videoOrientation = .landscapeLeft
            case .landscapeRight: videoOrientation = .landscapeRight
            case .portraitUpsideDown: videoOrientation = .portraitUpsideDown
            default: videoOrientation = .portrait
            }
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = videoOrientation
            }
        }

        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
    }
}

// MARK: - 5. CoreMLTouchGrassService

public struct TouchGrassAnalysisResult: Equatable, Sendable {
    public var confidence: Double
    public var greeneryPixelRatio: Double
    public var visionNatureScore: Double
    public var topLabel: String?
    public var isGrassDetected: Bool

    public init(
        confidence: Double,
        greeneryPixelRatio: Double,
        visionNatureScore: Double,
        topLabel: String? = nil,
        isGrassDetected: Bool
    ) {
        self.confidence = min(1, max(0, confidence))
        self.greeneryPixelRatio = min(1, max(0, greeneryPixelRatio))
        self.visionNatureScore = min(1, max(0, visionNatureScore))
        self.topLabel = topLabel
        self.isGrassDetected = isGrassDetected
    }
}

@MainActor
public final class CoreMLTouchGrassService: NSObject, ObservableObject {
    @Published public private(set) var latestResult: TouchGrassAnalysisResult = TouchGrassAnalysisResult(
        confidence: 0,
        greeneryPixelRatio: 0,
        visionNatureScore: 0,
        isGrassDetected: false
    )
    @Published public private(set) var isAnalyzing: Bool = false
    @Published public private(set) var isCameraActive: Bool = false
    @Published public private(set) var hasBundledCoreMLModel: Bool = false

    public let captureSession = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let analysisQueue = DispatchQueue(label: "wtf.onesecsakura.touchGrassQueue")
    private var lastFrameAnalyzedAt: Date = .distantPast

    #if canImport(CoreML)
    private var bundledVisionModel: VNCoreMLModel?
    #endif

    private nonisolated static let grassKeywords: Set<String> = [
        "grass", "lawn", "meadow", "turf", "pasture", "clover", "moss",
        "foliage", "plant", "leaf", "leaves", "greenery", "park", "garden",
        "fern", "shrub", "hedge", "outdoor", "nature", "field"
    ]

    public override init() {
        super.init()
        loadBundledCoreMLModelIfPresent()
    }

    private func loadBundledCoreMLModelIfPresent() {
        #if canImport(CoreML)
        if let modelURL = Bundle.main.url(forResource: "GrassDetectorModel", withExtension: "mlmodelc"),
           let mlModel = try? MLModel(contentsOf: modelURL),
           let vnModel = try? VNCoreMLModel(for: mlModel) {
            self.bundledVisionModel = vnModel
            self.hasBundledCoreMLModel = true
        }
        #endif
    }

    public func startCameraAnalysis() async {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
              let rearCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            return
        }

        let session = captureSession
        let output = videoOutput
        let queue = analysisQueue
        queue.async { [weak self] in
            guard let self else { return }
            if session.inputs.isEmpty {
                session.beginConfiguration()
                session.sessionPreset = .medium
                session.automaticallyConfiguresApplicationAudioSession = false
                if let input = try? AVCaptureDeviceInput(device: rearCamera), session.canAddInput(input) {
                    session.addInput(input)
                }
                output.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
                ]
                output.alwaysDiscardsLateVideoFrames = true
                output.setSampleBufferDelegate(self, queue: queue)
                if session.canAddOutput(output) {
                    session.addOutput(output)
                }
                session.commitConfiguration()
            }
            if !session.isRunning {
                session.startRunning()
            }
        }
        isCameraActive = true
    }

    public func stopCameraAnalysis() {
        let session = captureSession
        analysisQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
        isCameraActive = false
    }

    public func analyzeImage(_ image: UIImage) async -> TouchGrassAnalysisResult {
        isAnalyzing = true
        defer { isAnalyzing = false }

        guard let cgImage = image.cgImage else {
            return latestResult
        }

        let greenRatio = Self.computeHSVGreeneryRatio(cgImage: cgImage)
        let visionResult = await classifyWithVision(cgImage: cgImage)
        let combined = Self.combineScores(greeneryRatio: greenRatio, visionScore: visionResult.score, topLabel: visionResult.label)
        latestResult = combined
        return combined
    }

    public func simulateGrassDetection(detected: Bool) {
        latestResult = TouchGrassAnalysisResult(
            confidence: detected ? 0.92 : 0.12,
            greeneryPixelRatio: detected ? 0.78 : 0.05,
            visionNatureScore: detected ? 0.95 : 0.10,
            topLabel: detected ? "grass" : "indoor",
            isGrassDetected: detected
        )
    }

    // MARK: - Vision + HSV Classification

    private func classifyWithVision(cgImage: CGImage) async -> (score: Double, label: String?) {
        #if canImport(CoreML)
        let coreMLModel = bundledVisionModel
        #endif

        return await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            var bestScore: Double = 0
            var topLabel: String?

            #if canImport(CoreML)
            if let coreMLModel {
                let coreMLRequest = VNCoreMLRequest(model: coreMLModel)
                coreMLRequest.imageCropAndScaleOption = .centerCrop
                try? handler.perform([coreMLRequest])
                if let results = coreMLRequest.results as? [VNClassificationObservation] {
                    for obs in results.prefix(5) {
                        let lower = obs.identifier.lowercased()
                        if topLabel == nil { topLabel = obs.identifier }
                        if Self.grassKeywords.contains(where: { lower.contains($0) }) {
                            bestScore = max(bestScore, Double(obs.confidence))
                            topLabel = obs.identifier
                        }
                    }
                    if bestScore > 0 {
                        return (bestScore, topLabel)
                    }
                }
            }
            #endif

            let request = VNClassifyImageRequest()
            try? handler.perform([request])
            if let observations = request.results {
                for obs in observations.prefix(12) {
                    let lower = obs.identifier.lowercased()
                    if topLabel == nil { topLabel = obs.identifier }
                    if Self.grassKeywords.contains(where: { lower.contains($0) }) {
                        bestScore = max(bestScore, Double(obs.confidence))
                        topLabel = obs.identifier
                    }
                }
            }
            return (bestScore, topLabel)
        }.value
    }

    private nonisolated static func combineScores(
        greeneryRatio: Double,
        visionScore: Double,
        topLabel: String?
    ) -> TouchGrassAnalysisResult {
        // Require meaningful green pixel density OR strong Vision botanical classification
        let weighted: Double
        if visionScore > 0 {
            weighted = (0.45 * greeneryRatio) + (0.55 * visionScore)
        } else {
            weighted = greeneryRatio * 0.9
        }
        let detected = weighted >= 0.52 || (greeneryRatio >= 0.42 && visionScore >= 0.35)
        return TouchGrassAnalysisResult(
            confidence: weighted,
            greeneryPixelRatio: greeneryRatio,
            visionNatureScore: visionScore,
            topLabel: topLabel,
            isGrassDetected: detected
        )
    }

    private nonisolated static func computeHSVGreeneryRatio(cgImage: CGImage) -> Double {
        let sampleWidth = 96
        let sampleHeight = 96
        let bytesPerPixel = 4
        let bytesPerRow = sampleWidth * bytesPerPixel
        var rawBytes = [UInt8](repeating: 0, count: sampleHeight * bytesPerRow)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: &rawBytes,
                width: sampleWidth,
                height: sampleHeight,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return 0
        }

        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleWidth, height: sampleHeight))

        var greenPixels = 0
        let totalPixels = sampleWidth * sampleHeight

        for index in stride(from: 0, to: rawBytes.count, by: 4) {
            let r = Double(rawBytes[index]) / 255.0
            let g = Double(rawBytes[index + 1]) / 255.0
            let b = Double(rawBytes[index + 2]) / 255.0

            if isGrassGreenHSV(r: r, g: g, b: b) {
                greenPixels += 1
            }
        }

        return Double(greenPixels) / Double(max(1, totalPixels))
    }

    private nonisolated static func computeHSVGreeneryRatio(pixelBuffer: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return 0 }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let ptr = baseAddress.assumingMemoryBound(to: UInt8.self)

        let stepX = max(1, width / 64)
        let stepY = max(1, height / 64)
        var greenCount = 0
        var total = 0

        for y in stride(from: 0, to: height, by: stepY) {
            let rowPtr = ptr + y * bytesPerRow
            for x in stride(from: 0, to: width, by: stepX) {
                let offset = x * 4
                // BGRA pixel order
                let b = Double(rowPtr[offset]) / 255.0
                let g = Double(rowPtr[offset + 1]) / 255.0
                let r = Double(rowPtr[offset + 2]) / 255.0
                if isGrassGreenHSV(r: r, g: g, b: b) {
                    greenCount += 1
                }
                total += 1
            }
        }

        return Double(greenCount) / Double(max(1, total))
    }

    private nonisolated static func isGrassGreenHSV(r: Double, g: Double, b: Double) -> Bool {
        let maxVal = max(r, max(g, b))
        let minVal = min(r, min(g, b))
        let delta = maxVal - minVal
        guard maxVal > 0.12, maxVal < 0.96, delta > 0.04 else { return false }

        let saturation = delta / maxVal
        guard saturation >= 0.18 else { return false }

        var hueDegrees: Double
        if maxVal == r {
            hueDegrees = 60.0 * (((g - b) / delta).truncatingRemainder(dividingBy: 6.0))
        } else if maxVal == g {
            hueDegrees = 60.0 * (((b - r) / delta) + 2.0)
        } else {
            hueDegrees = 60.0 * (((r - g) / delta) + 4.0)
        }
        if hueDegrees < 0 { hueDegrees += 360.0 }

        // Grass/foliage spans yellow-green to emerald-green (55°..165°)
        return hueDegrees >= 55.0 && hueDegrees <= 165.0
    }
}

extension CoreMLTouchGrassService: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let greenRatio = Self.computeHSVGreeneryRatio(pixelBuffer: pixelBuffer)

        var visionScore: Double = 0
        var topLabel: String?
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        let request = VNClassifyImageRequest()
        try? handler.perform([request])
        if let observations = request.results {
            for obs in observations.prefix(10) {
                let lower = obs.identifier.lowercased()
                if topLabel == nil { topLabel = obs.identifier }
                if Self.grassKeywords.contains(where: { lower.contains($0) }) {
                    visionScore = max(visionScore, Double(obs.confidence))
                    topLabel = obs.identifier
                }
            }
        }

        let result = Self.combineScores(greeneryRatio: greenRatio, visionScore: visionScore, topLabel: topLabel)
        Task { @MainActor [weak self] in
            guard let self else { return }
            let now = Date()
            guard now.timeIntervalSince(self.lastFrameAnalyzedAt) >= 0.25 else { return }
            self.lastFrameAnalyzedAt = now
            self.latestResult = result
        }
    }
}

// MARK: - 6. NFCReaderService

public enum NFCScanPurpose: Sendable {
    case registerNewTag(name: String, actionMode: NFCActionMode, strictness: BlockStrictness)
    case unlockOrToggleBlock
    case unlockIntervention(expectedTagUIDHex: String?)
}

public enum NFCScanOutcome: Equatable, Sendable {
    case registered(NFCBlockConfig)
    case toggled(configName: String, isBlockNowActive: Bool)
    case unlocked(configName: String)
    case interventionTriggered(tagUIDHex: String)
    case failed(String)
}

@MainActor
public final class NFCReaderService: NSObject, ObservableObject {
    @Published public private(set) var isNFCAvailable: Bool = false
    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var lastScannedUIDHex: String?
    @Published public private(set) var lastOutcome: NFCScanOutcome?

    private let repository: AppGroupRepository
    private var currentPurpose: NFCScanPurpose = .unlockOrToggleBlock
    private var pendingContinuation: CheckedContinuation<NFCScanOutcome, Never>?

    #if canImport(CoreNFC)
    private var session: NFCNDEFReaderSession?
    #endif

    public init(repository: AppGroupRepository = .shared) {
        self.repository = repository
        super.init()
        #if canImport(CoreNFC)
        self.isNFCAvailable = NFCNDEFReaderSession.readingAvailable
        #else
        self.isNFCAvailable = false
        #endif
    }

    @discardableResult
    public func beginScan(purpose: NFCScanPurpose = .unlockOrToggleBlock) async -> NFCScanOutcome {
        currentPurpose = purpose
        isScanning = true

        #if canImport(CoreNFC)
        guard NFCNDEFReaderSession.readingAvailable else {
            isScanning = false
            let outcome = NFCScanOutcome.failed(
                L10n.tr("nfc.error.unavailable", defaultValue: "NFC scanning is unavailable on this device or Simulator.")
            )
            lastOutcome = outcome
            return outcome
        }

        return await withCheckedContinuation { continuation in
            self.pendingContinuation = continuation
            let ndefSession = NFCNDEFReaderSession(delegate: self, queue: .main, invalidateAfterFirstRead: true)
            ndefSession.alertMessage = L10n.tr(
                "nfc.scan.prompt",
                defaultValue: "Hold your iPhone near the paired NFC tag."
            )
            self.session = ndefSession
            ndefSession.begin()
        }
        #else
        isScanning = false
        let outcome = NFCScanOutcome.failed("CoreNFC is not available.")
        lastOutcome = outcome
        return outcome
        #endif
    }

    public func cancelScan() {
        #if canImport(CoreNFC)
        session?.invalidate()
        session = nil
        #endif
        isScanning = false
        resolvePending(.failed("Cancelled"))
    }

    /// Simulator / testing helper simulating a scanned NFC tag identifier.
    @discardableResult
    public func simulateTagScan(uidHex: String, purpose: NFCScanPurpose = .unlockOrToggleBlock) -> NFCScanOutcome {
        currentPurpose = purpose
        let outcome = handleScannedPayload(uidHex)
        lastOutcome = outcome
        return outcome
    }

    private func handleScannedPayload(_ rawIdentifier: String) -> NFCScanOutcome {
        let normalizedUID = rawIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        lastScannedUIDHex = normalizedUID

        switch currentPurpose {
        case .registerNewTag(let name, let actionMode, let strictness):
            var configs = repository.nfcBlockConfigs
            let config = NFCBlockConfig(
                tagName: name,
                tagUIDHex: normalizedUID,
                actionMode: actionMode,
                strictness: strictness,
                isBlockActive: actionMode == .lockOnly,
                lastScannedAt: Date()
            )
            configs.removeAll { $0.tagUIDHex.caseInsensitiveCompare(normalizedUID) == .orderedSame }
            configs.append(config)
            repository.nfcBlockConfigs = configs
            return .registered(config)

        case .unlockOrToggleBlock:
            var configs = repository.nfcBlockConfigs
            guard let index = configs.firstIndex(where: { $0.tagUIDHex.caseInsensitiveCompare(normalizedUID) == .orderedSame }) else {
                return .failed(L10n.tr("nfc.error.unknown_tag", defaultValue: "This NFC tag is not paired with one sec."))
            }

            configs[index].lastScannedAt = Date()
            switch configs[index].actionMode {
            case .toggleBlock:
                configs[index].isBlockActive.toggle()
            case .unlockOnly:
                configs[index].isBlockActive = false
            case .lockOnly:
                configs[index].isBlockActive = true
            case .triggerIntervention:
                repository.nfcBlockConfigs = configs
                return .interventionTriggered(tagUIDHex: normalizedUID)
            }
            let updated = configs[index]
            repository.nfcBlockConfigs = configs
            return .toggled(configName: updated.tagName, isBlockNowActive: updated.isBlockActive)

        case .unlockIntervention(let expected):
            if let expected,
               !expected.isEmpty,
               expected.caseInsensitiveCompare(normalizedUID) != .orderedSame {
                return .failed(L10n.tr("nfc.error.wrong_tag", defaultValue: "Wrong NFC tag scanned."))
            }
            var configs = repository.nfcBlockConfigs
            if let index = configs.firstIndex(where: { $0.tagUIDHex.caseInsensitiveCompare(normalizedUID) == .orderedSame }) {
                configs[index].isBlockActive = false
                configs[index].lastScannedAt = Date()
                let name = configs[index].tagName
                repository.nfcBlockConfigs = configs
                return .unlocked(configName: name)
            }
            return .unlocked(configName: normalizedUID)
        }
    }

    private func resolvePending(_ outcome: NFCScanOutcome) {
        isScanning = false
        lastOutcome = outcome
        pendingContinuation?.resume(returning: outcome)
        pendingContinuation = nil
    }
}

#if canImport(CoreNFC)
extension NFCReaderService: NFCNDEFReaderSessionDelegate {
    nonisolated public func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.session = nil
            if self.pendingContinuation != nil {
                self.resolvePending(.failed(error.localizedDescription))
            } else {
                self.isScanning = false
            }
        }
    }

    nonisolated public func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        let payloadText = messages
            .flatMap(\.records)
            .compactMap { record -> String? in
                if let text = String(data: record.payload, encoding: .utf8), !text.isEmpty {
                    return text
                }
                if !record.identifier.isEmpty {
                    return record.identifier.map { String(format: "%02X", $0) }.joined()
                }
                return nil
            }
            .first ?? UUID().uuidString

        Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = self.handleScannedPayload(payloadText)
            self.session = nil
            self.resolvePending(outcome)
        }
    }
}
#endif

// MARK: - 7. LocationGeofenceService

@MainActor
public final class LocationGeofenceService: NSObject, ObservableObject {
    @Published public private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published public private(set) var monitoredRuleIDs: Set<UUID> = []
    @Published public private(set) var lastLocationError: String?
    @Published public var triggeredInterventionLocation: LocationBlockConfig?

    private let locationManager = CLLocationManager()
    private let repository: AppGroupRepository

    public init(repository: AppGroupRepository = .shared) {
        self.repository = repository
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = locationManager.authorizationStatus
    }

    public func requestWhenInUseAuthorization() {
        locationManager.requestWhenInUseAuthorization()
    }

    public func requestAlwaysAuthorization() {
        locationManager.requestAlwaysAuthorization()
    }

    public func syncGeofences(with configs: [LocationBlockConfig]? = nil) {
        let targetConfigs = (configs ?? repository.locationBlockConfigs).filter(\.isEnabled)
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            lastLocationError = "Geofence monitoring is unavailable on this device."
            return
        }

        // Clear stale one sec regions
        for region in locationManager.monitoredRegions {
            if region.identifier.hasPrefix("onesec.loc.") {
                locationManager.stopMonitoring(for: region)
            }
        }

        var updatedIDs = Set<UUID>()
        // iOS limits region monitoring to 20 regions per app
        for config in targetConfigs.prefix(20) {
            let center = CLLocationCoordinate2D(latitude: config.latitude, longitude: config.longitude)
            let maxRadius = min(config.radiusMeters, locationManager.maximumRegionMonitoringDistance)
            let region = CLCircularRegion(
                center: center,
                radius: max(50, maxRadius),
                identifier: regionIdentifier(for: config.id)
            )
            region.notifyOnEntry = true
            region.notifyOnExit = true
            locationManager.startMonitoring(for: region)
            locationManager.requestState(for: region)
            updatedIDs.insert(config.id)
        }

        monitoredRuleIDs = updatedIDs
    }

    public func setSimulatedPresence(forLocationId id: UUID, isInside: Bool) {
        updatePresence(forLocationId: id, isInside: isInside)
    }

    // MARK: - Private Region Handling

    private func regionIdentifier(for id: UUID) -> String {
        "onesec.loc.\(id.uuidString)"
    }

    private func locationId(fromRegionIdentifier identifier: String) -> UUID? {
        guard identifier.hasPrefix("onesec.loc.") else { return nil }
        let uuidString = String(identifier.dropFirst("onesec.loc.".count))
        return UUID(uuidString: uuidString)
    }

    private func updatePresence(forLocationId id: UUID, isInside: Bool) {
        var configs = repository.locationBlockConfigs
        guard let index = configs.firstIndex(where: { $0.id == id }) else { return }
        let previous = configs[index].isCurrentlyInside
        configs[index].isCurrentlyInside = isInside
        let updated = configs[index]
        repository.locationBlockConfigs = configs

        if previous != isInside && updated.isInterventionTriggered {
            triggeredInterventionLocation = updated
        }
    }
}

extension LocationGeofenceService: CLLocationManagerDelegate {
    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            self?.authorizationStatus = status
            if status == .authorizedAlways || status == .authorizedWhenInUse {
                self?.syncGeofences()
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        Task { @MainActor [weak self] in
            guard let self, let id = self.locationId(fromRegionIdentifier: region.identifier) else { return }
            self.updatePresence(forLocationId: id, isInside: true)
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        Task { @MainActor [weak self] in
            guard let self, let id = self.locationId(fromRegionIdentifier: region.identifier) else { return }
            self.updatePresence(forLocationId: id, isInside: false)
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        guard state != .unknown else { return }
        let isInside = (state == .inside)
        Task { @MainActor [weak self] in
            guard let self, let id = self.locationId(fromRegionIdentifier: region.identifier) else { return }
            self.updatePresence(forLocationId: id, isInside: isInside)
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        Task { @MainActor [weak self] in
            self?.lastLocationError = error.localizedDescription
        }
    }
}
