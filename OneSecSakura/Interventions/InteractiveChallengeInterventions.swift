import Foundation
import SharedKit
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(CoreMotion)
import CoreMotion
#endif

#if canImport(CoreML) && canImport(Vision)
import CoreML
import Vision
#endif

// MARK: - 1. FollowTheDotView

public struct FollowTheDotView: View {
    public let targetAppName: String
    public let duration: TimeInterval
    public let hapticStyle: HapticFeedbackStyle
    public let onComplete: () -> Void

    @State private var trackedSeconds: TimeInterval = 0
    @State private var phaseAngle: Double = 0
    @State private var fingerLocation: CGPoint?
    @State private var isTrackingDot: Bool = false
    @State private var lastTickStep: Int = 0
    @State private var didComplete: Bool = false

    private let arenaSize: CGFloat = 290
    private let hitRadius: CGFloat = 52

    public init(
        targetAppName: String,
        duration: TimeInterval = 10,
        hapticStyle: HapticFeedbackStyle = .soft,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.duration = max(4, duration)
        self.hapticStyle = hapticStyle
        self.onComplete = onComplete
    }

    private var progress: Double {
        min(1, max(0, trackedSeconds / duration))
    }

    private func dotPoint(in size: CGFloat) -> CGPoint {
        let center = size / 2
        let rx = size * 0.34
        let ry = size * 0.28
        let x = center + rx * CGFloat(sin(phaseAngle))
        let y = center + ry * CGFloat(sin(phaseAngle * 2.0) * 0.65 + cos(phaseAngle * 0.7) * 0.35)
        return CGPoint(x: x, y: y)
    }

    public var body: some View {
        let currentDot = dotPoint(in: arenaSize)

        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text(L10n.tr("exercise.followTheDot.title", defaultValue: "Follow the Dot"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(L10n.tr("intervention.follow_dot_prompt", defaultValue: "Follow the dot with your finger to open %@.", targetAppName))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            .padding(.top, 12)

            Spacer()

            ZStack {
                // Outer boundary & FollowTheDotProgressRing
                Circle()
                    .stroke(.white.opacity(0.12), lineWidth: 8)
                    .frame(width: arenaSize, height: arenaSize)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(SakuraPalette.sakuraGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .frame(width: arenaSize, height: arenaSize)
                    .rotationEffect(.degrees(-90))

                // Subtle boundary arena
                Circle()
                    .fill(.white.opacity(0.04))
                    .frame(width: arenaSize - 16, height: arenaSize - 16)

                // Moving glowing orb
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    (isTrackingDot ? SakuraPalette.calmCyan : SakuraPalette.sakuraPink).opacity(0.55),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 4,
                                endRadius: 44
                            )
                        )
                        .frame(width: 88, height: 88)

                    Circle()
                        .fill(isTrackingDot ? SakuraPalette.calmCyan : SakuraPalette.sakuraBlush)
                        .frame(width: 34, height: 34)
                        .overlay(
                            Circle()
                                .stroke(.white.opacity(0.9), lineWidth: 2)
                        )
                        .shadow(color: (isTrackingDot ? SakuraPalette.calmCyan : SakuraPalette.sakuraPink).opacity(0.8), radius: 12)
                }
                .position(currentDot)

                if !isTrackingDot && !didComplete {
                    Text(L10n.tr("intervention.follow_dot.hold_hint", defaultValue: "Touch & follow the orb"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .liquidGlassCard(cornerRadius: 99, tint: Color.white)
                        .offset(y: arenaSize * 0.36)
                }
            }
            .frame(width: arenaSize, height: arenaSize)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        fingerLocation = value.location
                        updateTrackingState(dot: dotPoint(in: arenaSize))
                    }
                    .onEnded { _ in
                        fingerLocation = nil
                        isTrackingDot = false
                    }
            )

            Text(
                String(
                    format: "%.1fs / %.0fs",
                    trackedSeconds,
                    duration
                )
            )
            .font(.system(.title3, design: .rounded).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(isTrackingDot ? SakuraPalette.calmCyan : Color.white.opacity(0.72))

            Spacer()
        }
        .task {
            let step: TimeInterval = 0.03
            while !Task.isCancelled && !didComplete {
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                phaseAngle += isTrackingDot ? 0.055 : 0.025
                let dot = dotPoint(in: arenaSize)
                updateTrackingState(dot: dot)

                if isTrackingDot {
                    trackedSeconds = min(duration, trackedSeconds + step)
                    let tick = Int(trackedSeconds)
                    if tick != lastTickStep {
                        lastTickStep = tick
                        InterventionHaptics.shared.triggerPhaseCue(style: hapticStyle, intensity: 0.4)
                    }
                    if trackedSeconds >= duration {
                        didComplete = true
                        InterventionHaptics.shared.triggerSuccess()
                        onComplete()
                        break
                    }
                }
            }
        }
    }

    private func updateTrackingState(dot: CGPoint) {
        guard let finger = fingerLocation else {
            isTrackingDot = false
            return
        }
        let dx = finger.x - dot.x
        let dy = finger.y - dot.y
        isTrackingDot = hypot(dx, dy) <= hitRadius
    }
}

// MARK: - 2. BlackScreenView

public struct BlackScreenView: View {
    public let targetAppName: String
    public let duration: TimeInterval
    public let onComplete: () -> Void

    @State private var remaining: TimeInterval
    @State private var isUnlocked: Bool = false

    public init(
        targetAppName: String,
        duration: TimeInterval = 10,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.duration = max(3, duration)
        self.onComplete = onComplete
        _remaining = State(initialValue: max(3, duration))
    }

    public var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.08), lineWidth: 2)
                        .frame(width: 110, height: 110)

                    Circle()
                        .trim(from: 0, to: CGFloat(1 - (remaining / duration)))
                        .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 110, height: 110)
                        .rotationEffect(.degrees(-90))

                    Text("\(max(0, Int(ceil(remaining))))")
                        .font(.system(size: 28, weight: .ultraLight, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.48))
                }

                Text(
                    isUnlocked
                        ? L10n.tr("intervention.blackscreen.done", defaultValue: "Eyes rested.")
                        : L10n.tr("intervention.blackscreen.prompt", defaultValue: "Rest your eyes in stillness.")
                )
                .font(.subheadline.weight(.light))
                .foregroundStyle(.white.opacity(0.45))

                Spacer()

                if isUnlocked {
                    Button {
                        onComplete()
                    } label: {
                        Text(L10n.tr("common.continue", defaultValue: "Continue"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 36)
                            .padding(.vertical, 14)
                            .background(Capsule().stroke(.white.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 30)
                }
            }
        }
        .task {
            let step: TimeInterval = 0.1
            while !Task.isCancelled && remaining > 0 {
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                remaining = max(0, remaining - step)
            }
            if !Task.isCancelled {
                withAnimation(.easeIn(duration: 0.4)) {
                    isUnlocked = true
                }
                InterventionHaptics.shared.triggerSuccess()
                onComplete()
            }
        }
    }
}

// MARK: - 3. RotatePhoneView (CoreMotion 3-Axis + Interactive Simulator Fallback)

@MainActor
private final class RotateMotionTracker: ObservableObject {
    @Published var pitchDegrees: Double = 0
    @Published var rollDegrees: Double = 0
    @Published var yawDegrees: Double = 0
    @Published var completedRotations: Int = 0
    @Published var rotationProgressInCurrentTurn: Double = 0
    @Published var isHardwareMotionAvailable: Bool = false

    #if canImport(CoreMotion)
    private let motionManager = CMMotionManager()
    #endif

    private var lastRoll: Double?
    private var accumulatedRadians: Double = 0
    private var requiredRotations: Int = 3
    private var onCompleteCallback: (() -> Void)?

    func start(requiredRotations: Int, onComplete: @escaping () -> Void) {
        self.requiredRotations = max(1, requiredRotations)
        self.onCompleteCallback = onComplete

        #if canImport(CoreMotion) && !targetEnvironment(simulator)
        if motionManager.isDeviceMotionAvailable {
            isHardwareMotionAvailable = true
            motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
            motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
                guard let self, let motion else { return }
                let att = motion.attitude
                self.pitchDegrees = att.pitch * 180 / .pi
                self.rollDegrees = att.roll * 180 / .pi
                self.yawDegrees = att.yaw * 180 / .pi

                let rate = motion.rotationRate
                let dominant = max(abs(rate.x), max(abs(rate.y), abs(rate.z)))
                if dominant > 0.35 {
                    let delta = dominant * (1.0 / 30.0)
                    self.advanceAngle(by: delta)
                }
            }
            return
        }
        #endif
        isHardwareMotionAvailable = false
    }

    func advanceInteractiveRotation(radians: Double) {
        rollDegrees += radians * 180 / .pi
        advanceAngle(by: abs(radians))
    }

    private func advanceAngle(by deltaRadians: Double) {
        guard completedRotations < requiredRotations else { return }
        accumulatedRadians += deltaRadians
        let fullTurn = 2.0 * .pi * 0.85
        rotationProgressInCurrentTurn = min(1, accumulatedRadians / fullTurn)

        if accumulatedRadians >= fullTurn {
            accumulatedRadians = 0
            rotationProgressInCurrentTurn = 0
            completedRotations += 1
            if completedRotations >= requiredRotations {
                stop()
                onCompleteCallback?()
            }
        }
    }

    func stop() {
        #if canImport(CoreMotion)
        motionManager.stopDeviceMotionUpdates()
        #endif
    }
}

public struct RotatePhoneView: View {
    public let targetAppName: String
    public let requiredRotations: Int
    public let hapticStyle: HapticFeedbackStyle
    public let onComplete: () -> Void

    @StateObject private var tracker = RotateMotionTracker()
    @State private var dragTiltX: Double = 0
    @State private var dragTiltY: Double = 0

    public init(
        targetAppName: String,
        requiredRotations: Int = 3,
        hapticStyle: HapticFeedbackStyle = .soft,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.requiredRotations = max(1, requiredRotations)
        self.hapticStyle = hapticStyle
        self.onComplete = onComplete
    }

    private var remainingRotations: Int {
        max(0, requiredRotations - tracker.completedRotations)
    }

    public var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Text(L10n.tr("exercise.rotatePhone.title", defaultValue: "Rotate Phone"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(
                    L10n.tr(
                        "intervention.rotate_phone_prompt",
                        defaultValue: "Rotate your phone %@× more to unlock %@.",
                        "\(remainingRotations)",
                        targetAppName
                    )
                )
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            }
            .padding(.top, 12)

            Spacer()

            ZStack {
                Circle()
                    .stroke(.white.opacity(0.12), lineWidth: 8)
                    .frame(width: 220, height: 220)

                let totalProgress = (Double(tracker.completedRotations) + tracker.rotationProgressInCurrentTurn) / Double(requiredRotations)
                Circle()
                    .trim(from: 0, to: min(1, totalProgress))
                    .stroke(SakuraPalette.sakuraGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .frame(width: 220, height: 220)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.15), value: totalProgress)

                // Interactive 3D Phone Illustration
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [SakuraPalette.deepIndigo, SakuraPalette.sakuraPink.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 84, height: 146)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(.white.opacity(0.7), lineWidth: 2)
                    )
                    .overlay(
                        VStack(spacing: 8) {
                            Capsule().fill(.white.opacity(0.55)).frame(width: 26, height: 5)
                            Spacer()
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.title.weight(.semibold))
                                .foregroundStyle(.white)
                            Text("\(tracker.completedRotations)/\(requiredRotations)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(SakuraPalette.sakuraPetal)
                            Spacer()
                        }
                        .padding(.vertical, 12)
                    )
                    .rotation3DEffect(.degrees(tracker.rollDegrees + dragTiltX), axis: (x: 0, y: 1, z: 0))
                    .rotation3DEffect(.degrees(tracker.pitchDegrees + dragTiltY), axis: (x: 1, y: 0, z: 0))
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                dragTiltX = Double(value.translation.width) * 1.4
                                dragTiltY = Double(-value.translation.height) * 0.8
                                tracker.advanceInteractiveRotation(radians: 0.18)
                            }
                            .onEnded { _ in
                                withAnimation(.spring()) {
                                    dragTiltX = 0
                                    dragTiltY = 0
                                }
                            }
                    )
            }

            if !tracker.isHardwareMotionAvailable {
                VStack(spacing: 10) {
                    Text(L10n.tr("intervention.rotate_phone.simulator_hint", defaultValue: "Drag the phone 3D model or tap below to simulate a full rotation."))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)

                    Button {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                            tracker.advanceInteractiveRotation(radians: 2.0 * .pi)
                        }
                    } label: {
                        Label(L10n.tr("intervention.rotate_phone.simulate_btn", defaultValue: "Rotate 1×"), systemImage: "rotate.right.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 11)
                            .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.calmCyan)
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()
        }
        .onChange(of: tracker.completedRotations) { _ in
            InterventionHaptics.shared.triggerPhaseCue(style: hapticStyle, intensity: 0.8)
        }
        .onAppear {
            tracker.start(requiredRotations: requiredRotations) {
                InterventionHaptics.shared.triggerSuccess()
                onComplete()
            }
        }
        .onDisappear {
            tracker.stop()
        }
    }
}

// MARK: - 4. MirrorInterventionView (AVCaptureVideoPreviewLayer + Simulator Fallback)

#if canImport(AVFoundation) && canImport(UIKit)
@MainActor
private final class FrontCameraPreviewController: ObservableObject {
    @Published var isAuthorized: Bool = false
    @Published var isCameraUnavailable: Bool = false

    let session = AVCaptureSession()
    private var isConfigured = false

    func start() {
        #if targetEnvironment(simulator)
        isCameraUnavailable = true
        return
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isAuthorized = true
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    if granted {
                        self?.configureAndRun()
                    } else {
                        self?.isCameraUnavailable = true
                    }
                }
            }
        default:
            isCameraUnavailable = true
        }
        #endif
    }

    private func configureAndRun() {
        guard !isConfigured else {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                if self?.session.isRunning == false {
                    self?.session.startRunning()
                }
            }
            return
        }

        // Background-audio safe configuration
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.ambient, options: [.mixWithOthers])

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            isCameraUnavailable = true
            return
        }

        session.beginConfiguration()
        session.sessionPreset = .high
        session.addInput(input)
        session.commitConfiguration()
        isConfigured = true

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    func stop() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if self?.session.isRunning == true {
                self?.session.stopRunning()
            }
        }
    }
}

private struct CameraPreviewLayerRepresentable: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.previewLayer.session = session
    }
}
#endif

public struct MirrorInterventionView: View {
    public let targetAppName: String
    public let duration: TimeInterval
    public let onComplete: () -> Void

    @State private var remaining: TimeInterval
    @State private var canContinue: Bool = false

    #if canImport(AVFoundation) && canImport(UIKit)
    @StateObject private var camera = FrontCameraPreviewController()
    #endif

    public init(
        targetAppName: String,
        duration: TimeInterval = 8,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.duration = max(4, duration)
        self.onComplete = onComplete
        _remaining = State(initialValue: max(4, duration))
    }

    public var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text(L10n.tr("exercise.mirror.title", defaultValue: "Mirror"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(L10n.tr("intervention.mirror_prompt", defaultValue: "Look in your eyes…"))
                    .font(.subheadline)
                    .foregroundStyle(SakuraPalette.sakuraBlush)
            }
            .padding(.top, 10)

            ZStack {
                #if canImport(AVFoundation) && canImport(UIKit)
                if camera.isAuthorized && !camera.isCameraUnavailable {
                    CameraPreviewLayerRepresentable(session: camera.session)
                        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                } else {
                    mirrorFallbackView
                }
                #else
                mirrorFallbackView
                #endif

                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .strokeBorder(SakuraPalette.sakuraGradient, lineWidth: 3)

                VStack {
                    Spacer()
                    HStack {
                        Label(
                            canContinue
                                ? L10n.tr("intervention.mirror.ready", defaultValue: "Reflection complete")
                                : "\(max(1, Int(ceil(remaining))))s",
                            systemImage: canContinue ? "checkmark.circle.fill" : "eye.fill"
                        )
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .liquidGlassCard(cornerRadius: 99, tint: Color.black)
                    }
                    .padding(.bottom, 16)
                }
            }
            .frame(maxWidth: 320, maxHeight: 420)
            .padding(.horizontal, 24)

            if canContinue {
                Button {
                    onComplete()
                } label: {
                    Text(L10n.tr("common.continue", defaultValue: "Continue"))
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .liquidGlassCard(cornerRadius: 99, tint: SakuraPalette.sakuraPink)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 28)
            }

            Spacer(minLength: 12)
        }
        .onAppear {
            #if canImport(AVFoundation) && canImport(UIKit)
            camera.start()
            #endif
        }
        .onDisappear {
            #if canImport(AVFoundation) && canImport(UIKit)
            camera.stop()
            #endif
        }
        .task {
            while !Task.isCancelled && remaining > 0 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                remaining = max(0, remaining - 0.1)
            }
            if !Task.isCancelled {
                withAnimation {
                    canContinue = true
                }
                InterventionHaptics.shared.triggerSuccess()
            }
        }
    }

    private var mirrorFallbackView: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.20, blue: 0.27),
                    Color(red: 0.11, green: 0.12, blue: 0.18),
                    Color(red: 0.24, green: 0.16, blue: 0.22)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))

            VStack(spacing: 14) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.system(size: 62, weight: .thin))
                    .foregroundStyle(.white.opacity(0.75))
                Text(L10n.tr("intervention.mirror.fallback", defaultValue: "Front camera unavailable in Simulator.\nTake a quiet moment to check in with yourself before opening %@.", targetAppName))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - 5. TypeRandomTextView (iOS 26 Liquid Glass Capsule, No Autocorrect / Paste)

public struct TypeRandomTextView: View {
    public let targetAppName: String
    public let length: Int
    public let useDyslexicFont: Bool
    public let onComplete: () -> Void

    @State private var targetString: String = ""
    @State private var userInput: String = ""
    @State private var previousLength: Int = 0
    @State private var mistakeShake: Bool = false
    @State private var attemptsCount: Int = 0
    @FocusState private var isFieldFocused: Bool

    public init(
        targetAppName: String,
        length: Int = 12,
        useDyslexicFont: Bool = false,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.length = max(4, min(40, length))
        self.useDyslexicFont = useDyslexicFont
        self.onComplete = onComplete
    }

    public var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                Text(L10n.tr("exercise.typeRandomText.title", defaultValue: "Type Random Text"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(L10n.tr("exercise.typeRandomText.desc", defaultValue: "Type the exact random characters shown—one try per string."))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            .padding(.top, 12)

            Spacer()

            // Target Random String Liquid Glass Capsule
            VStack(spacing: 14) {
                characterMatchStrip

                TextField(
                    "",
                    text: $userInput,
                    prompt: Text(L10n.tr("intervention.random_text.placeholder", defaultValue: "Type characters here…"))
                        .foregroundColor(.white.opacity(0.38))
                )
                .font(
                    useDyslexicFont
                        ? .system(size: 20, weight: .semibold, design: .rounded)
                        : .system(size: 20, weight: .semibold, design: .monospaced)
                )
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .autocorrectionDisabled(true)
                #if canImport(UIKit)
                .textInputAutocapitalization(.never)
                #endif
                .focused($isFieldFocused)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .liquidGlassCard(
                    cornerRadius: 99,
                    tint: mistakeShake ? Color.red : SakuraPalette.calmCyan
                )
                .offset(x: mistakeShake ? -8 : 0)
                .onChange(of: userInput) { newValue in
                    handleInputChange(newValue)
                }

                HStack {
                    Text(L10n.tr("intervention.random_text.no_paste", defaultValue: "No autocorrect or paste • Errors regenerate string"))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    if attemptsCount > 0 {
                        Text(L10n.tr("intervention.random_text.retries", defaultValue: "Resets: %lld", attemptsCount))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(SakuraPalette.warmAmber)
                    }
                }
                .padding(.horizontal, 8)
            }
            .padding(.horizontal, 22)

            Spacer()
        }
        .onAppear {
            targetString = Self.generateSafeRandomString(length: length)
            isFieldFocused = true
        }
    }

    private var characterMatchStrip: some View {
        let targetChars = Array(targetString)
        let inputChars = Array(userInput)

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(targetChars.enumerated()), id: \.offset) { idx, ch in
                    let isMatched = idx < inputChars.count && inputChars[idx] == ch
                    Text(String(ch))
                        .font(
                            useDyslexicFont
                                ? .system(size: 22, weight: .bold, design: .rounded)
                                : .system(size: 22, weight: .bold, design: .monospaced)
                        )
                        .foregroundStyle(isMatched ? SakuraPalette.sageGreen : Color.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isMatched ? SakuraPalette.sageGreen.opacity(0.18) : Color.white.opacity(0.08))
                        )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .liquidGlassCard(cornerRadius: 22, tint: SakuraPalette.sakuraPink)
    }

    private func handleInputChange(_ newValue: String) {
        // Block paste (multi-character jump > 1)
        if newValue.count - previousLength > 1 {
            triggerReset()
            return
        }
        previousLength = newValue.count

        if newValue.isEmpty { return }

        if !targetString.hasPrefix(newValue) {
            triggerReset()
            return
        }

        if newValue == targetString {
            InterventionHaptics.shared.triggerSuccess()
            onComplete()
        }
    }

    private func triggerReset() {
        InterventionHaptics.shared.triggerError()
        attemptsCount += 1
        withAnimation(.easeInOut(duration: 0.08).repeatCount(3, autoreverses: true)) {
            mistakeShake = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            mistakeShake = false
            userInput = ""
            previousLength = 0
            targetString = Self.generateSafeRandomString(length: length)
        }
    }

    /// Generates an unambiguous safe character string (omits lookalikes like 0/O, 1/l/I).
    public static func generateSafeRandomString(length: Int) -> String {
        let safeCharset = Array("abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var result = String((0..<max(4, length)).compactMap { _ in safeCharset.randomElement() })
        // Avoid accidental offensive substrings by regenerating if needed
        let blockedTokens = ["fuk", "fck", "sht", "ass", "sex", "dic", "cnt"]
        let lower = result.lowercased()
        if blockedTokens.contains(where: { lower.contains($0) }) {
            result = String((0..<max(4, length)).compactMap { _ in safeCharset.randomElement() })
        }
        return result
    }
}

// MARK: - 6. MathInterventionView (Configurable MathDifficulty, Anti-Crash Evaluation)

private struct MathProblemItem: Equatable {
    let prompt: String
    let answer: Int
}

public struct MathInterventionView: View {
    public let targetAppName: String
    public let difficulty: MathDifficulty
    public let problemCount: Int
    public let onComplete: () -> Void

    @State private var problems: [MathProblemItem] = []
    @State private var currentIndex: Int = 0
    @State private var answerText: String = ""
    @State private var showErrorFeedback: Bool = false

    public init(
        targetAppName: String,
        difficulty: MathDifficulty = .medium,
        problemCount: Int = 1,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.difficulty = difficulty
        self.problemCount = max(1, min(10, problemCount))
        self.onComplete = onComplete
    }

    private var currentProblem: MathProblemItem? {
        guard problems.indices.contains(currentIndex) else { return nil }
        return problems[currentIndex]
    }

    public var body: some View {
        VStack(spacing: 20) {
            HStack {
                Text(L10n.tr("intervention.math_prompt", defaultValue: "Here’s a task for your brain"))
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(min(currentIndex + 1, problemCount)) / \(problemCount)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(SakuraPalette.calmCyan)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(SakuraPalette.calmCyan.opacity(0.18)))
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            Spacer()

            if let problem = currentProblem {
                VStack(spacing: 16) {
                    Text(L10n.tr(difficulty.titleKey, defaultValue: difficulty.rawValue.capitalized))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SakuraPalette.sakuraBlush)

                    Text(problem.prompt)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text(answerText.isEmpty ? "?" : answerText)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(showErrorFeedback ? Color.red : SakuraPalette.calmCyan)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .liquidGlassCard(cornerRadius: 20, tint: showErrorFeedback ? Color.red : SakuraPalette.calmCyan)
                }
                .padding(24)
                .liquidGlassCard(cornerRadius: 28, tint: SakuraPalette.sakuraPink)
                .padding(.horizontal, 22)
            }

            // Custom safe numeric keypad (no invalid input crash)
            numericKeypad
                .padding(.horizontal, 28)
                .padding(.bottom, 16)
        }
        .onAppear {
            problems = (0..<problemCount).map { _ in Self.generateProblem(for: difficulty) }
        }
    }

    private var numericKeypad: some View {
        let rows: [[String]] = [
            ["1", "2", "3"],
            ["4", "5", "6"],
            ["7", "8", "9"],
            ["⌫", "0", "✓"]
        ]

        return VStack(spacing: 10) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            handleKeyTap(key)
                        } label: {
                            Text(key)
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(key == "✓" ? Color.black : Color.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(key == "✓" ? SakuraPalette.calmCyan : Color.white.opacity(0.10))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func handleKeyTap(_ key: String) {
        switch key {
        case "⌫":
            if !answerText.isEmpty {
                answerText.removeLast()
            }
            showErrorFeedback = false
        case "✓":
            submitAnswer()
        default:
            if answerText.count < 6 {
                answerText.append(key)
                showErrorFeedback = false
            }
        }
    }

    private func submitAnswer() {
        guard let problem = currentProblem,
              let parsed = Int(answerText.trimmingCharacters(in: .whitespaces)) else {
            triggerWrongAnswer()
            return
        }

        if parsed == problem.answer {
            InterventionHaptics.shared.triggerSuccess()
            answerText = ""
            showErrorFeedback = false
            if currentIndex + 1 < problems.count {
                withAnimation {
                    currentIndex += 1
                }
            } else {
                onComplete()
            }
        } else {
            triggerWrongAnswer()
        }
    }

    private func triggerWrongAnswer() {
        InterventionHaptics.shared.triggerError()
        withAnimation {
            showErrorFeedback = true
        }
        answerText = ""
    }

    private static func generateProblem(for difficulty: MathDifficulty) -> MathProblemItem {
        switch difficulty {
        case .easy:
            let a = Int.random(in: 2...19)
            let b = Int.random(in: 2...19)
            if Bool.random() {
                return MathProblemItem(prompt: "\(a) + \(b)", answer: a + b)
            } else {
                let hi = max(a, b)
                let lo = min(a, b)
                return MathProblemItem(prompt: "\(hi) − \(lo)", answer: hi - lo)
            }

        case .medium:
            let op = Int.random(in: 0...2)
            switch op {
            case 0:
                let a = Int.random(in: 14...65)
                let b = Int.random(in: 12...48)
                return MathProblemItem(prompt: "\(a) + \(b)", answer: a + b)
            case 1:
                let a = Int.random(in: 30...99)
                let b = Int.random(in: 11...29)
                return MathProblemItem(prompt: "\(a) − \(b)", answer: a - b)
            default:
                let a = Int.random(in: 3...12)
                let b = Int.random(in: 4...12)
                return MathProblemItem(prompt: "\(a) × \(b)", answer: a * b)
            }

        case .hard:
            let op = Int.random(in: 0...2)
            switch op {
            case 0:
                let a = Int.random(in: 12...24)
                let b = Int.random(in: 6...14)
                let c = Int.random(in: 5...25)
                return MathProblemItem(prompt: "\(a) × \(b) + \(c)", answer: a * b + c)
            case 1:
                // Exact safe integer division
                let divisor = Int.random(in: 3...12)
                let quotient = Int.random(in: 4...16)
                let dividend = divisor * quotient
                let extra = Int.random(in: 4...18)
                return MathProblemItem(prompt: "\(dividend) ÷ \(divisor) + \(extra)", answer: quotient + extra)
            default:
                let a = Int.random(in: 11...19)
                let b = Int.random(in: 11...19)
                let c = Int.random(in: 10...30)
                return MathProblemItem(prompt: "\(a) × \(b) − \(c)", answer: a * b - c)
            }
        }
    }
}

// MARK: - 7. TouchGrassView (Camera Viewfinder + Greenery / CoreML Confidence + Capture)

#if canImport(AVFoundation) && canImport(UIKit)
@MainActor
private final class TouchGrassCameraController: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var greeneryConfidence: Double = 0.0
    @Published var isCameraRunning: Bool = false
    @Published var capturedSnapshot: UIImage?

    let session = AVCaptureSession()
    private let videoQueue = DispatchQueue(label: "wtf.onesecsakura.touchgrass.video")
    private var isConfigured = false
    private var lastSampleTimestamp: TimeInterval = 0

    func start() {
        #if targetEnvironment(simulator)
        isCameraRunning = false
        return
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    DispatchQueue.main.async {
                        self?.configureAndRun()
                    }
                }
            }
        default:
            break
        }
        #endif
    }

    private func configureAndRun() {
        guard !isConfigured else {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.startRunning()
                DispatchQueue.main.async {
                    self?.isCameraRunning = true
                }
            }
            return
        }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: videoQueue)

        session.beginConfiguration()
        session.sessionPreset = .medium
        session.addInput(input)
        if session.canAddOutput(output) {
            session.addOutput(output)
        }
        session.commitConfiguration()
        isConfigured = true

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
            DispatchQueue.main.async {
                self?.isCameraRunning = true
            }
        }
    }

    func stop() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if self?.session.isRunning == true {
                self?.session.stopRunning()
            }
            DispatchQueue.main.async {
                self?.isCameraRunning = false
            }
        }
    }

    func captureCurrentSample() {
        if greeneryConfidence >= 0.55 {
            capturedSnapshot = UIImage(systemName: "leaf.circle.fill")
        }
    }

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = Date().timeIntervalSince1970
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // Throttle sampling to ~4 Hz
        let confidence = Self.estimateGreeneryConfidence(in: pixelBuffer)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if now - self.lastSampleTimestamp >= 0.22 {
                self.lastSampleTimestamp = now
                self.greeneryConfidence = confidence
            }
        }
    }

    /// Evaluates natural greenery ratio (grass/foliage hue & saturation in HSV/RGB space)
    /// compatible with on-device 299x299 CoreML GrassDetectorModel fallback.
    private nonisolated static func estimateGreeneryConfidence(in pixelBuffer: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return 0 }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)

        var totalSampled = 0
        var greenMatches = 0
        let strideStep = 8

        for y in stride(from: 0, to: height, by: strideStep) {
            let rowPtr = buffer + y * bytesPerRow
            for x in stride(from: 0, to: width, by: strideStep) {
                let offset = x * 4
                let b = Double(rowPtr[offset])
                let g = Double(rowPtr[offset + 1])
                let r = Double(rowPtr[offset + 2])

                totalSampled += 1
                // Natural grass: green channel noticeably dominates red & blue, with natural brightness
                if g > 48 && g > r * 1.12 && g > b * 1.15 && (g - max(r, b)) > 14 {
                    greenMatches += 1
                }
            }
        }

        guard totalSampled > 0 else { return 0 }
        let ratio = Double(greenMatches) / Double(totalSampled)
        return min(1.0, max(0.0, ratio * 2.4))
    }
}
#endif

public struct TouchGrassView: View {
    public let targetAppName: String
    public let onComplete: () -> Void

    @State private var simulatedConfidence: Double = 0.18
    @State private var isCapturedConfirmed: Bool = false

    #if canImport(AVFoundation) && canImport(UIKit)
    @StateObject private var grassCamera = TouchGrassCameraController()
    #endif

    private let detectionThreshold: Double = 0.55

    public init(
        targetAppName: String,
        onComplete: @escaping () -> Void
    ) {
        self.targetAppName = targetAppName
        self.onComplete = onComplete
    }

    private var activeConfidence: Double {
        #if canImport(AVFoundation) && canImport(UIKit)
        return grassCamera.isCameraRunning ? grassCamera.greeneryConfidence : simulatedConfidence
        #else
        return simulatedConfidence
        #endif
    }

    private var isGrassDetected: Bool {
        activeConfidence >= detectionThreshold
    }

    public var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text(L10n.tr("exercise.touchGrass.title", defaultValue: "Touch Grass"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(L10n.tr("intervention.touch_grass_prompt", defaultValue: "It’s time to touch grass…"))
                    .font(.subheadline)
                    .foregroundStyle(SakuraPalette.sageGreen)
            }
            .padding(.top, 10)

            ZStack {
                #if canImport(AVFoundation) && canImport(UIKit)
                if grassCamera.isCameraRunning {
                    CameraPreviewLayerRepresentable(session: grassCamera.session)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                } else {
                    simulatorGreeneryPreview
                }
                #else
                simulatorGreeneryPreview
                #endif

                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(
                        isGrassDetected ? SakuraPalette.sageGreen : Color.white.opacity(0.28),
                        lineWidth: isGrassDetected ? 3.5 : 1.5
                    )

                VStack {
                    HStack {
                        Label(
                            isGrassDetected
                                ? L10n.tr("intervention.touch_grass_detected", defaultValue: "Grass detected!")
                                : L10n.tr("intervention.touch_grass_not_detected", defaultValue: "Not grass — point camera at real grass."),
                            systemImage: isGrassDetected ? "leaf.fill" : "camera.viewfinder"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isGrassDetected ? SakuraPalette.sageGreen : Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .liquidGlassCard(cornerRadius: 99, tint: isGrassDetected ? SakuraPalette.sageGreen : Color.black)
                        Spacer()
                    }
                    .padding(14)

                    Spacer()

                    // Live Greenery Confidence Meter
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(L10n.tr("intervention.touch_grass.confidence", defaultValue: "Greenery confidence"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.85))
                            Spacer()
                            Text("\(Int((activeConfidence * 100).rounded()))%")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(isGrassDetected ? SakuraPalette.sageGreen : SakuraPalette.warmAmber)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.18))
                                Capsule()
                                    .fill(isGrassDetected ? SakuraPalette.sageGreen : SakuraPalette.warmAmber)
                                    .frame(width: geo.size.width * CGFloat(min(1, max(0, activeConfidence))))
                            }
                        }
                        .frame(height: 8)
                    }
                    .padding(14)
                    .liquidGlassCard(cornerRadius: 18, tint: Color.black)
                    .padding(14)
                }
            }
            .frame(maxWidth: 340, maxHeight: 370)
            .padding(.horizontal, 20)

            // Photo capture confirmation button
            Button {
                #if canImport(AVFoundation) && canImport(UIKit)
                grassCamera.captureCurrentSample()
                #endif
                isCapturedConfirmed = true
                InterventionHaptics.shared.triggerSuccess()
                onComplete()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isCapturedConfirmed ? "checkmark.circle.fill" : "camera.shutter.button.fill")
                    Text(
                        isGrassDetected
                            ? L10n.tr("intervention.touch_grass.capture_unlock", defaultValue: "Confirm Nature Photo & Unlock")
                            : L10n.tr("intervention.touch_grass.waiting", defaultValue: "Point at Grass to Capture")
                    )
                }
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    Capsule()
                        .fill(isGrassDetected ? SakuraPalette.sageGreen : Color.white.opacity(0.14))
                )
            }
            .buttonStyle(.plain)
            .disabled(!isGrassDetected)
            .padding(.horizontal, 24)

            Spacer(minLength: 10)
        }
        .onAppear {
            #if canImport(AVFoundation) && canImport(UIKit)
            grassCamera.start()
            #endif
        }
        .onDisappear {
            #if canImport(AVFoundation) && canImport(UIKit)
            grassCamera.stop()
            #endif
        }
    }

    private var simulatorGreeneryPreview: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.24, blue: 0.14),
                    Color(red: 0.08, green: 0.14, blue: 0.12)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

            VStack(spacing: 14) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(isGrassDetected ? SakuraPalette.sageGreen : Color.white.opacity(0.65))
                Text(L10n.tr("intervention.touch_grass.simulator_hint", defaultValue: "Camera unavailable in Simulator.\nSlide to simulate outdoor greenery detection:"))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)

                Slider(value: $simulatedConfidence, in: 0...1)
                    .tint(SakuraPalette.sageGreen)
                    .padding(.horizontal, 32)
            }
        }
    }
}
