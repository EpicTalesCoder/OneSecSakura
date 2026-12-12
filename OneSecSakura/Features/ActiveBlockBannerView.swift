import SharedKit
import SwiftUI

public struct ActiveBlockBannerView: View {
    @ObservedObject var viewModel: AppStateViewModel
    let onTapBanner: (BlockSession?) -> Void

    public init(viewModel: AppStateViewModel, onTapBanner: @escaping (BlockSession?) -> Void) {
        self.viewModel = viewModel
        self.onTapBanner = onTapBanner
    }

    public var body: some View {
        let sessions = viewModel.bannerVisibleBlockSessions
        let smartActive = viewModel.hasAnyActiveSmartBlock

        if !sessions.isEmpty || smartActive {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                let primarySession = sessions.first
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(
                                (primarySession?.isStrict == true ? SakuraTheme.strictCrimson : SakuraTheme.sakuraPink)
                                    .opacity(0.18)
                            )
                            .frame(width: 40, height: 40)
                        Image(systemName: primarySession?.status == .paused ? "pause.circle.fill" : (primarySession?.isStrict == true ? "lock.shield.fill" : "hand.raised.fill"))
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(primarySession?.isStrict == true ? SakuraTheme.strictCrimson : SakuraTheme.sakuraPink)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(bannerTitle(primarySession: primarySession, sessionsCount: sessions.count))
                                .sakuraAccessibleFont(size: 14, weight: .semibold)
                                .lineLimit(1)

                            if sessions.count > 1 {
                                Text("+\(sessions.count - 1)")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(SakuraTheme.oneSecCyan.opacity(0.22), in: Capsule())
                                    .foregroundStyle(SakuraTheme.oneSecCyan)
                            }
                        }

                        if let session = primarySession {
                            let remaining = session.remainingSeconds(at: context.date)
                            HStack(spacing: 6) {
                                Text(session.status == .paused
                                     ? L10n.tr("block.paused_label", defaultValue: "Paused • %@ left", SakuraTheme.formatDuration(remaining))
                                     : "\(L10n.tr("block.time_left", defaultValue: "Time Left")): \(SakuraTheme.formatDuration(remaining))")
                                    .sakuraAccessibleFont(size: 12, weight: .medium, design: .monospaced)
                                    .foregroundStyle(.secondary)

                                Text(session.isStrict
                                     ? L10n.tr("block.strictness.strict", defaultValue: "Strict")
                                     : L10n.tr("block.strictness.soft", defaultValue: "Soft"))
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background((session.isStrict ? SakuraTheme.strictCrimson : SakuraTheme.matchaMint).opacity(0.16), in: Capsule())
                                    .foregroundStyle(session.isStrict ? SakuraTheme.strictCrimson : SakuraTheme.matchaMint)
                            }
                        } else {
                            Text(smartBlockSubtitle(at: context.date))
                                .sakuraAccessibleFont(size: 12, weight: .medium)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    if let session = primarySession, session.allowsPause {
                        Button {
                            if session.status == .paused {
                                viewModel.resumeBlockSession(id: session.id)
                            } else {
                                viewModel.pauseBlockSession(id: session.id)
                            }
                        } label: {
                            Image(systemName: session.status == .paused ? "play.fill" : "pause.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(SakuraTheme.brandGradient, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(session.status == .paused
                            ? L10n.tr("block.resume_session", defaultValue: "Resume")
                            : L10n.tr("block.pause_session", defaultValue: "Pause"))
                    } else if primarySession?.isStrict == true {
                        Image(systemName: "lock.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SakuraTheme.strictCrimson)
                            .padding(8)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .sakuraGlassCard(cornerRadius: 24, tint: primarySession?.isStrict == true ? SakuraTheme.strictCrimson : SakuraTheme.sakuraPink)
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .onTapGesture {
                    onTapBanner(primarySession)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func bannerTitle(primarySession: BlockSession?, sessionsCount: Int) -> String {
        if let session = primarySession {
            return session.name
        }
        return L10n.tr("overview.active_block_banner", defaultValue: "Active Block Session")
    }

    private func smartBlockSubtitle(at date: Date) -> String {
        if viewModel.phoneFreeMorning.isBlockingActive(at: date) {
            return L10n.tr("block.kind.phoneFreeMorning", defaultValue: "Phone-Free Morning")
        }
        if viewModel.stepCountBlock.isBlockingActive {
            return "\(L10n.tr("block.kind.stepCount", defaultValue: "Step Count Block")) (\(viewModel.stepCountBlock.currentStepsToday)/\(viewModel.stepCountBlock.dailyStepGoal))"
        }
        if let loc = viewModel.locationBlocks.first(where: { $0.isBlockingActive }) {
            return "\(L10n.tr("block.kind.location", defaultValue: "Location Rule")): \(loc.name)"
        }
        if let nfc = viewModel.nfcBlocks.first(where: { $0.isBlockActive }) {
            return "\(L10n.tr("block.kind.nfc", defaultValue: "NFC Block")): \(nfc.tagName)"
        }
        return L10n.tr("shield.title.all_apps_blocked", defaultValue: "All apps are blocked.")
    }
}
