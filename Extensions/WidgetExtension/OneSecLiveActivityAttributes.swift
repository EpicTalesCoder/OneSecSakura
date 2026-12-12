import ActivityKit
import Foundation
import SharedKit
import SwiftUI
import WidgetKit

// MARK: - Live Activity Attributes (Dynamic Island & Lock Screen Countdown)

@available(iOS 16.1, *)
public struct OneSecTimerActivityAttributes: ActivityAttributes {
    public enum ActivityKind: String, Codable, Hashable, Sendable {
        case blockSession
        case interventionWindow
        case phoneFreeMorning
    }

    public struct ContentState: Codable, Hashable, Sendable {
        public var title: String
        public var subtitle: String
        public var intentionEmoji: String?
        public var startedAt: Date
        public var endsAt: Date
        public var isPaused: Bool
        public var isStrict: Bool

        public init(
            title: String,
            subtitle: String,
            intentionEmoji: String? = nil,
            startedAt: Date,
            endsAt: Date,
            isPaused: Bool = false,
            isStrict: Bool = false
        ) {
            self.title = title
            self.subtitle = subtitle
            self.intentionEmoji = intentionEmoji
            self.startedAt = startedAt
            self.endsAt = endsAt
            self.isPaused = isPaused
            self.isStrict = isStrict
        }
    }

    public var sessionId: String
    public var kind: ActivityKind
    public var appName: String

    public init(sessionId: String, kind: ActivityKind, appName: String) {
        self.sessionId = sessionId
        self.kind = kind
        self.appName = appName
    }
}

// MARK: - Live Activity & Dynamic Island Widget

@available(iOS 16.2, *)
public struct OneSecLiveActivityWidget: Widget {
    private let sakuraPink = Color(red: 0.898, green: 0.361, blue: 0.541)
    private let oneSecCyan = Color(red: 0.322, green: 0.839, blue: 0.922)

    public init() {}

    public var body: some WidgetConfiguration {
        ActivityConfiguration(for: OneSecTimerActivityAttributes.self) { context in
            // Lock Screen / Notification Center Banner
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image("SakuraCatFocus")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if let emoji = context.state.intentionEmoji {
                                Text(emoji)
                            }
                            Text(context.state.title)
                                .font(.headline)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Text(context.state.subtitle)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        if context.state.isPaused {
                            Text("PAUSED")
                                .font(.caption.bold())
                                .foregroundStyle(sakuraPink)
                        } else {
                            Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                                .font(.title3.bold().monospacedDigit())
                                .foregroundStyle(oneSecCyan)
                        }
                        if context.state.isStrict {
                            Label("Strict", systemImage: "lock.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(sakuraPink)
                        }
                    }
                }

                if !context.state.isPaused {
                    ProgressView(
                        timerInterval: context.state.startedAt...context.state.endsAt,
                        countsDown: true
                    ) {
                        EmptyView()
                    }
                    .tint(sakuraPink)
                }
            }
            .padding(14)
            .activityBackgroundTint(Color(red: 0.11, green: 0.10, blue: 0.17))
            .activitySystemActionForegroundColor(oneSecCyan)
            .widgetURL(deepLink(for: context.attributes))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: context.attributes.kind == .blockSession ? "lock.shield.fill" : "wind")
                            .foregroundStyle(sakuraPink)
                        Text(context.state.intentionEmoji ?? "🌸")
                    }
                    .font(.headline)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isPaused {
                        Text("PAUSED")
                            .font(.caption.bold())
                            .foregroundStyle(sakuraPink)
                    } else {
                        Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(oneSecCyan)
                    }
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.state.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(context.state.subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    if !context.state.isPaused {
                        ProgressView(
                            timerInterval: context.state.startedAt...context.state.endsAt,
                            countsDown: true
                        ) {
                            EmptyView()
                        }
                        .tint(sakuraPink)
                        .padding(.top, 4)
                    }
                }
            } compactLeading: {
                Image(systemName: context.attributes.kind == .blockSession ? "lock.shield.fill" : "leaf.fill")
                    .foregroundStyle(sakuraPink)
            } compactTrailing: {
                if context.state.isPaused {
                    Image(systemName: "pause.fill")
                        .foregroundStyle(sakuraPink)
                } else {
                    Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(oneSecCyan)
                        .frame(maxWidth: 52)
                }
            } minimal: {
                Image(systemName: "cat.fill")
                    .foregroundStyle(sakuraPink)
            }
            .widgetURL(deepLink(for: context.attributes))
            .keylineTint(sakuraPink)
        }
    }

    private func deepLink(for attributes: OneSecTimerActivityAttributes) -> URL? {
        if attributes.kind == .blockSession, let uuid = UUID(uuidString: attributes.sessionId) {
            return DeepLinkRoute.showBlockSession(id: uuid).url()
        }
        return DeepLinkRoute.intervene(appId: attributes.appName).url()
    }
}
