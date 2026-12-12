import Foundation
import SharedKit
import SwiftUI

#if canImport(AVFoundation)
import AVFoundation
#endif

// MARK: - Local Lightweight Breath Audio Cue Engine

@MainActor
private final class BreathAudioCueEngine: ObservableObject {
    @Published var isMuted: Bool = false
    @Published var voiceGuidanceEnabled: Bool = true

    #if canImport(AVFoundation)
    private let synthesizer = AVSpeechSynthesizer()
    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    #endif

    init() {
        configureAudioSession()
    }

    private func configureAudioSession() {
        #if canImport(AVFoundation) && os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        #endif
    }

    func playChime(frequency: Double = 432, duration: Double = 0.45) {
        guard !isMuted else { return }
        #if canImport(AVFoundation)
        let sampleRate: Double = 44_100
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        if let channel = buffer.floatChannelData?[0] {
            for i in 0..<Int(frameCount) {
                let t = Double(i) / sampleRate
                let envelope = exp(-5.0 * t) * sin(min(1.0, t / 0.02) * .pi / 2.0)
                let sample = Float(0.18 * envelope * sin(2.0 * .pi * frequency * t))
                channel[i] = sample
            }
        }

        if audioEngine == nil {
            let engine = AVAudioEngine()
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            try? engine.start()
            self.audioEngine = engine
            self.playerNode = node
        }

        guard let node = playerNode else { return }
        if !(audioEngine?.isRunning ?? false) {
            try? audioEngine?.start()
        }
        node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if !node.isPlaying {
            node.play()
        }
        #endif
    }

    func speakCue(_ text: String) {
        guard !isMuted, voiceGuidanceEnabled else { return }
        #if canImport(AVFoundation)
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.44
        utterance.pitchMultiplier = 0.96
        utterance.volume = 0.55
        synthesizer.speak(utterance)
        #endif
    }

    func stopAll() {
        #if canImport(AVFoundation)
        synthesizer.stopSpeaking(at: .immediate)
        playerNode?.stop()
        audioEngine?.stop()
        #endif
    }
}

// MARK: - 1. BreathingInterventionView (OneSec + Sakura Blossom Concentric Wave)

public struct BreathingInterventionView: View {
    public let targetAppName: String
    public let duration: TimeInterval
    public let phrases: [String]
    public let accentColor: Color
    public let hapticStyle: HapticFeedbackStyle
    public let onComplete: () -> Void

    @State private var elapsed: TimeInterval = 0
    @State private var isRunning: Bool = true
    @State private var lastPhaseIndex: Int = -1
    @State private var hasCompleted: Bool = false
    @State private var petalRotation: Double = 0

    private let tickInterval: TimeInterval = 0.05

    public init(
        targetAppName: String,
        duration: TimeInterval = 6,
        phrases: [String] = [],
        accentColor: Color = SakuraPalette.sakuraPink,
        hapticStyle: HapticFeedbackStyle = .soft,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.duration = max(3, duration)
        self.phrases = phrases
        self.accentColor = accentColor
        self.hapticStyle = hapticStyle
        self.onComplete = onComplete
    }

    private var progress: Double {
        min(1, max(0, elapsed / duration))
    }

    /// 0..0.45 = Inhale (expand), 0.45..0.58 = Hold, 0.58..1.0 = Exhale (contract)
    private var breathPhase: (index: Int, label: String, scale: CGFloat) {
        let cycleProgress = (elapsed.truncatingRemainder(dividingBy: max(4, min(duration, 8)))) / max(4, min(duration, 8))
        let defaultInhale = L10n.tr("intervention.breathe_in", defaultValue: "Breathe in deeply")
        let defaultHold = L10n.tr("intervention.hold", defaultValue: "Hold")
        let defaultExhale = L10n.tr("intervention.breathe_out", defaultValue: "Breathe out")

        let phraseIn = phrases.indices.contains(0) && !phrases[0].isEmpty ? phrases[0] : defaultInhale
        let phraseHold = phrases.indices.contains(1) && !phrases[1].isEmpty ? phrases[1] : defaultHold
        let phraseOut = phrases.indices.contains(2) && !phrases[2].isEmpty ? phrases[2] : defaultExhale

        if cycleProgress < 0.45 {
            let t = cycleProgress / 0.45
            let eased = 0.5 - 0.5 * cos(.pi * t)
            return (0, phraseIn, 0.52 + 0.48 * CGFloat(eased))
        } else if cycleProgress < 0.58 {
            return (1, phraseHold, 1.0)
        } else {
            let t = (cycleProgress - 0.58) / 0.42
            let eased = 0.5 - 0.5 * cos(.pi * t)
            return (2, phraseOut, 1.0 - 0.48 * CGFloat(eased))
        }
    }

    public var body: some View {
        let current = breathPhase

        VStack(spacing: 28) {
            Spacer()

            ZStack {
                // Outer progress ring
                Circle()
                    .stroke(.white.opacity(0.10), lineWidth: 5)
                    .frame(width: 268, height: 268)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            colors: [accentColor, SakuraPalette.sakuraBlush, SakuraPalette.calmCyan, accentColor],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .frame(width: 268, height: 268)
                    .rotationEffect(.degrees(-90))

                // Concentric OneSec + Sakura blossom petal waves
                ForEach(0..<4, id: \.self) { ringIndex in
                    let offsetScale = current.scale * CGFloat(1.0 - Double(ringIndex) * 0.14)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    accentColor.opacity(0.42 - Double(ringIndex) * 0.06),
                                    SakuraPalette.sakuraBlush.opacity(0.18),
                                    SakuraPalette.calmCyan.opacity(0.06)
                                ],
                                center: .center,
                                startRadius: 8,
                                endRadius: 120
                            )
                        )
                        .frame(width: 230, height: 230)
                        .scaleEffect(offsetScale)
                }

                // 5-petal subtle Sakura geometry
                ForEach(0..<5, id: \.self) { petal in
                    Ellipse()
                        .fill(
                            LinearGradient(
                                colors: [SakuraPalette.sakuraPetal.opacity(0.40), accentColor.opacity(0.16)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 48, height: 84)
                        .offset(y: -48 * current.scale)
                        .rotationEffect(.degrees(Double(petal) * 72 + petalRotation))
                        .scaleEffect(0.7 + 0.3 * current.scale)
                }

                // Core OneSec open-circle emblem
                Circle()
                    .trim(from: 0.08, to: 0.92)
                    .stroke(.white.opacity(0.92), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 64, height: 64)
                    .rotationEffect(.degrees(-45 + petalRotation * 0.4))
                    .scaleEffect(0.85 + 0.25 * current.scale)
            }
            .animation(.easeInOut(duration: 0.18), value: current.scale)

            VStack(spacing: 10) {
                Text(current.label)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.3), value: current.label)

                Text(
                    hasCompleted
                        ? L10n.tr("intervention.breathing.ready", defaultValue: "Take a conscious choice about %@", targetAppName)
                        : L10n.tr("intervention.breathing.remaining", defaultValue: "%llds remaining", max(1, Int(ceil(duration - elapsed))))
                )
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.70))
            }
            .padding(.horizontal, 28)

            Spacer()

            if hasCompleted {
                Button {
                    onComplete()
                } label: {
                    Text(L10n.tr("common.continue", defaultValue: "Continue"))
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .liquidGlassCard(cornerRadius: 99, tint: accentColor)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task {
            while isRunning && !hasCompleted {
                try? await Task.sleep(nanoseconds: UInt64(tickInterval * 1_000_000_000))
                guard isRunning else { break }
                elapsed = min(duration, elapsed + tickInterval)
                petalRotation += 0.35

                let phaseIdx = breathPhase.index
                if phaseIdx != lastPhaseIndex {
                    lastPhaseIndex = phaseIdx
                    InterventionHaptics.shared.triggerPhaseCue(style: hapticStyle, intensity: phaseIdx == 0 ? 0.65 : 0.45)
                }

                if elapsed >= duration {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        hasCompleted = true
                    }
                    InterventionHaptics.shared.triggerSuccess()
                    onComplete()
                    break
                }
            }
        }
        .onDisappear {
            isRunning = false
        }
    }
}

// MARK: - 2. MinimalBreathingView (Ultra-Clean Minimal Ring)

public struct MinimalBreathingView: View {
    public let targetAppName: String
    public let duration: TimeInterval
    public let customPrompt: String?
    public let hapticStyle: HapticFeedbackStyle
    public let onComplete: () -> Void

    @State private var elapsed: TimeInterval = 0
    @State private var isActive: Bool = true
    @State private var lastInhaleState: Bool?

    public init(
        targetAppName: String,
        duration: TimeInterval = 6,
        customPrompt: String? = nil,
        hapticStyle: HapticFeedbackStyle = .soft,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.duration = max(3, duration)
        self.customPrompt = customPrompt
        self.hapticStyle = hapticStyle
        self.onComplete = onComplete
    }

    private var cycleNormalized: Double {
        let half = max(2.0, duration / 2.0)
        let cycle = half * 2.0
        return (elapsed.truncatingRemainder(dividingBy: cycle)) / cycle
    }

    private var isInhaling: Bool {
        cycleNormalized < 0.5
    }

    private var ringScale: CGFloat {
        let p = cycleNormalized < 0.5 ? (cycleNormalized / 0.5) : (1.0 - (cycleNormalized - 0.5) / 0.5)
        let eased = 0.5 - 0.5 * cos(.pi * p)
        return 0.58 + 0.42 * CGFloat(eased)
    }

    public var body: some View {
        VStack(spacing: 36) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(.white.opacity(0.14), lineWidth: 2)
                    .frame(width: 210, height: 210)

                Circle()
                    .stroke(.white.opacity(0.88), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .frame(width: 210, height: 210)
                    .scaleEffect(ringScale)

                Text("\(max(0, Int(ceil(duration - elapsed))))")
                    .font(.system(size: 30, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.85))
            }
            .animation(.easeInOut(duration: 0.12), value: ringScale)

            Text(
                customPrompt?.isEmpty == false
                    ? (customPrompt ?? "")
                    : (isInhaling
                        ? L10n.tr("intervention.breathe_in", defaultValue: "Breathe in deeply")
                        : L10n.tr("intervention.breathe_out", defaultValue: "Breathe out"))
            )
            .font(.title3.weight(.regular))
            .foregroundStyle(.white.opacity(0.9))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 36)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.55))
        .task {
            let step: TimeInterval = 0.05
            while isActive && elapsed < duration {
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                guard isActive else { break }
                elapsed = min(duration, elapsed + step)
                if lastInhaleState != isInhaling {
                    lastInhaleState = isInhaling
                    InterventionHaptics.shared.triggerPhaseCue(style: hapticStyle, intensity: 0.45)
                }
                if elapsed >= duration {
                    InterventionHaptics.shared.triggerSuccess()
                    onComplete()
                    break
                }
            }
        }
        .onDisappear {
            isActive = false
        }
    }
}

// MARK: - 3. GuidedBreathingView (All 9 GuidedBreathingPatterns)

public struct GuidedBreathingView: View {
    public let availablePatterns: [GuidedBreathingPattern]
    public let hapticStyle: HapticFeedbackStyle
    public let onComplete: () -> Void

    @State private var selectedPattern: GuidedBreathingPattern
    @State private var totalSessionDuration: TimeInterval
    @State private var elapsedSession: TimeInterval = 0
    @State private var isPaused: Bool = false
    @State private var showPatternPicker: Bool = false
    @State private var lastPhaseKey: String = ""

    @StateObject private var audioEngine = BreathAudioCueEngine()

    private let durationPresets: [TimeInterval] = [30, 60, 120, 180, 300]

    public init(
        initialPattern: GuidedBreathingPattern = .boxBreathing,
        availablePatterns: [GuidedBreathingPattern] = GuidedBreathingPattern.allCases,
        hapticStyle: HapticFeedbackStyle = .soft,
        onComplete: @escaping () -> Void
    ) {
        let patterns = availablePatterns.isEmpty ? GuidedBreathingPattern.allCases : availablePatterns
        self.availablePatterns = patterns
        self.hapticStyle = hapticStyle
        self.onComplete = onComplete
        _selectedPattern = State(initialValue: patterns.contains(initialPattern) ? initialPattern : patterns[0])
        _totalSessionDuration = State(initialValue: initialPattern.defaultDurationSeconds)
    }

    private enum BreathSegment {
        case inhale, holdAfterInhale, exhale, holdAfterExhale

        var displayLabel: String {
            switch self {
            case .inhale: return L10n.tr("intervention.breathe_in", defaultValue: "Breathe in deeply")
            case .holdAfterInhale, .holdAfterExhale: return L10n.tr("intervention.hold", defaultValue: "Hold")
            case .exhale: return L10n.tr("intervention.breathe_out", defaultValue: "Breathe out")
            }
        }

        var shortCue: String {
            switch self {
            case .inhale: return "Inhale"
            case .holdAfterInhale, .holdAfterExhale: return "Hold"
            case .exhale: return "Exhale"
            }
        }

        var chimeFrequency: Double {
            switch self {
            case .inhale: return 528
            case .holdAfterInhale: return 432
            case .exhale: return 396
            case .holdAfterExhale: return 349
            }
        }
    }

    private var currentSegmentState: (segment: BreathSegment, segmentRemaining: TimeInterval, progressScale: CGFloat) {
        let t = selectedPattern.cycleTimings
        let totalCycle = max(1, t.inhale + t.holdAfterInhale + t.exhale + t.holdAfterExhale)
        let cyclePos = elapsedSession.truncatingRemainder(dividingBy: totalCycle)

        if cyclePos < t.inhale {
            let frac = cyclePos / max(0.1, t.inhale)
            let scale = 0.55 + 0.45 * CGFloat(0.5 - 0.5 * cos(.pi * frac))
            return (.inhale, max(0, t.inhale - cyclePos), scale)
        } else if cyclePos < t.inhale + t.holdAfterInhale {
            let rem = (t.inhale + t.holdAfterInhale) - cyclePos
            return (.holdAfterInhale, max(0, rem), 1.0)
        } else if cyclePos < t.inhale + t.holdAfterInhale + t.exhale {
            let into = cyclePos - (t.inhale + t.holdAfterInhale)
            let frac = into / max(0.1, t.exhale)
            let scale = 1.0 - 0.45 * CGFloat(0.5 - 0.5 * cos(.pi * frac))
            return (.exhale, max(0, t.exhale - into), scale)
        } else {
            let into = cyclePos - (t.inhale + t.holdAfterInhale + t.exhale)
            return (.holdAfterExhale, max(0, t.holdAfterExhale - into), 0.55)
        }
    }

    public var body: some View {
        let state = currentSegmentState
        let sessionProgress = min(1, max(0, elapsedSession / max(1, totalSessionDuration)))

        VStack(spacing: 18) {
            // Pattern Picker & Audio Controls Header
            HStack(spacing: 10) {
                Button {
                    showPatternPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "lungs.fill")
                            .foregroundStyle(SakuraPalette.calmCyan)
                        Text(L10n.tr(selectedPattern.titleKey, defaultValue: selectedPattern.rawValue))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    audioEngine.voiceGuidanceEnabled.toggle()
                } label: {
                    Image(systemName: audioEngine.voiceGuidanceEnabled ? "waveform.circle.fill" : "waveform.circle")
                        .font(.title3)
                        .foregroundStyle(audioEngine.voiceGuidanceEnabled ? SakuraPalette.sakuraBlush : Color.white.opacity(0.45))
                }

                Button {
                    audioEngine.isMuted.toggle()
                } label: {
                    Image(systemName: audioEngine.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.title3)
                        .foregroundStyle(audioEngine.isMuted ? Color.white.opacity(0.45) : SakuraPalette.calmCyan)
                }
            }
            .padding(.horizontal, 20)

            // Pattern subtitle & cycle cadence pill
            VStack(spacing: 6) {
                Text(L10n.tr(selectedPattern.subtitleKey, defaultValue: ""))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                cadenceBadges
            }

            Spacer()

            // Animated Guided Orb
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.10), lineWidth: 6)
                    .frame(width: 244, height: 244)

                Circle()
                    .trim(from: 0, to: sessionProgress)
                    .stroke(SakuraPalette.sakuraGradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 244, height: 244)
                    .rotationEffect(.degrees(-90))

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                SakuraPalette.calmCyan.opacity(0.55),
                                SakuraPalette.sakuraPink.opacity(0.32),
                                .clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: 115
                        )
                    )
                    .frame(width: 215, height: 215)
                    .scaleEffect(state.progressScale)

                VStack(spacing: 4) {
                    Text(state.segment.displayLabel)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                    Text(String(format: "%.1fs", state.segmentRemaining))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SakuraPalette.sakuraPetal)
                }
            }
            .animation(.easeInOut(duration: 0.12), value: state.progressScale)

            // Duration selector pills
            HStack(spacing: 8) {
                ForEach(durationPresets, id: \.self) { preset in
                    Button {
                        totalSessionDuration = preset
                        elapsedSession = 0
                    } label: {
                        Text(preset >= 60 ? "\(Int(preset / 60))m" : "\(Int(preset))s")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(totalSessionDuration == preset ? Color.black : Color.white.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(totalSessionDuration == preset ? SakuraPalette.calmCyan : Color.white.opacity(0.1))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            // Liquid Glass Controls: Pause/Resume & Complete
            HStack(spacing: 12) {
                Button {
                    isPaused.toggle()
                } label: {
                    Label(
                        isPaused ? L10n.tr("common.resume", defaultValue: "Resume") : L10n.tr("common.pause", defaultValue: "Pause"),
                        systemImage: isPaused ? "play.fill" : "pause.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .liquidGlassCard(cornerRadius: 99, tint: Color.white)
                }
                .buttonStyle(.plain)

                Button {
                    audioEngine.stopAll()
                    onComplete()
                } label: {
                    Text(L10n.tr("common.done", defaultValue: "Done"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .sheet(isPresented: $showPatternPicker) {
            NavigationStack {
                List {
                    ForEach(GuidedBreathingPattern.allCases) { pattern in
                        Button {
                            selectedPattern = pattern
                            elapsedSession = 0
                            lastPhaseKey = ""
                            showPatternPicker = false
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.tr(pattern.titleKey, defaultValue: pattern.rawValue))
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text(L10n.tr(pattern.subtitleKey, defaultValue: ""))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(cadenceText(for: pattern))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(SakuraPalette.sakuraPink)
                                }
                                Spacer()
                                if pattern == selectedPattern {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(SakuraPalette.sakuraPink)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .navigationTitle(L10n.tr("exercise.guidedBreathwork.title", defaultValue: "Guided Breathwork"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.tr("common.close", defaultValue: "Close")) {
                            showPatternPicker = false
                        }
                    }
                }
            }
        }
        .task(id: selectedPattern) {
            let step: TimeInterval = 0.05
            while !Task.isCancelled && elapsedSession < totalSessionDuration {
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                guard !isPaused else { continue }
                elapsedSession = min(totalSessionDuration, elapsedSession + step)

                let segment = currentSegmentState.segment
                let key = "\(selectedPattern.rawValue)-\(segment.shortCue)"
                if key != lastPhaseKey {
                    lastPhaseKey = key
                    audioEngine.playChime(frequency: segment.chimeFrequency)
                    audioEngine.speakCue(segment.shortCue)
                    InterventionHaptics.shared.triggerPhaseCue(style: hapticStyle, intensity: segment == .inhale ? 0.65 : 0.45)
                }

                if elapsedSession >= totalSessionDuration {
                    audioEngine.stopAll()
                    InterventionHaptics.shared.triggerSuccess()
                    onComplete()
                    break
                }
            }
        }
        .onDisappear {
            audioEngine.stopAll()
        }
    }

    private var cadenceBadges: some View {
        let t = selectedPattern.cycleTimings
        return HStack(spacing: 8) {
            cadenceBadge("In \(formatSeconds(t.inhale))")
            if t.holdAfterInhale > 0 {
                cadenceBadge("Hold \(formatSeconds(t.holdAfterInhale))")
            }
            cadenceBadge("Out \(formatSeconds(t.exhale))")
            if t.holdAfterExhale > 0 {
                cadenceBadge("Rest \(formatSeconds(t.holdAfterExhale))")
            }
        }
    }

    private func cadenceBadge(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(.white.opacity(0.10)))
    }

    private func cadenceText(for pattern: GuidedBreathingPattern) -> String {
        let t = pattern.cycleTimings
        return "In \(formatSeconds(t.inhale)) • Hold \(formatSeconds(t.holdAfterInhale)) • Out \(formatSeconds(t.exhale)) • Rest \(formatSeconds(t.holdAfterExhale))"
    }

    private func formatSeconds(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))s" : String(format: "%.1fs", value)
    }
}
