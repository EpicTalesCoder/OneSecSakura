import CoreData
import Foundation
import SharedKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Share Extension saving shared URLs into CoreData (`CDReadingListItem`)
/// and Healthy Alternatives (`AppGroupRepository.shared`).
public final class ShareViewController: UIViewController {
    private let repository = AppGroupRepository.shared
    private let persistence = PersistenceController.shared

    private var extractedURL: URL?
    private var extractedTitle: String = ""
    private var isSaved = false

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        extractSharedItem()
    }

    private func extractSharedItem() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            presentShareCard(url: nil, title: "")
            return
        }

        let providers = items.flatMap { $0.attachments ?? [] }
        if let urlProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.url.identifier) }) {
            urlProvider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { [weak self] item, _ in
                DispatchQueue.main.async {
                    let resolvedURL: URL? = (item as? URL) ?? (item as? String).flatMap(URL.init(string:))
                    let title = items.first?.attributedContentText?.string
                        ?? resolvedURL?.host
                        ?? "Saved Link"
                    self?.presentShareCard(url: resolvedURL, title: title)
                }
            }
            return
        }

        if let textProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) {
            textProvider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { [weak self] item, _ in
                DispatchQueue.main.async {
                    let text = (item as? String) ?? ""
                    let resolvedURL = Self.firstURL(in: text)
                    let title = resolvedURL?.host ?? text
                    self?.presentShareCard(url: resolvedURL, title: title)
                }
            }
            return
        }

        presentShareCard(url: nil, title: "")
    }

    private static func firstURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let range = NSRange(text.startIndex..., in: text)
        return detector.firstMatch(in: text, options: [], range: range)?.url
    }

    private func presentShareCard(url: URL?, title: String) {
        self.extractedURL = url
        self.extractedTitle = title.isEmpty ? (url?.host ?? "Reading List") : title

        let cardView = ReadingListShareCardView(
            initialTitle: self.extractedTitle,
            url: url,
            onSave: { [weak self] finalTitle, estimatedMinutes in
                self?.saveToReadingList(title: finalTitle, estimatedMinutes: estimatedMinutes)
            },
            onCancel: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            }
        )

        let host = UIHostingController(rootView: cardView)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    private func saveToReadingList(title: String, estimatedMinutes: Int) {
        guard !isSaved, let url = extractedURL else {
            extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            return
        }
        isSaved = true

        // 1. Persist to CoreData ReadingListItem in App Group SQLite store
        let context = persistence.viewContext
        let item = CDReadingListItem(context: context)
        item.title = title
        item.url = url
        item.addedDate = Date()
        item.readingDurationEstimate = TimeInterval(max(1, estimatedMinutes) * 60)
        try? persistence.saveContextIfNeeded(context)

        // 2. Mirror into Healthy Alternatives list in AppGroupRepository
        var alternatives = repository.healthyAlternatives()
        let host = url.host ?? url.absoluteString
        let newAlternative = HealthyAlternativeItem(
            title: title,
            subtitle: host,
            emoji: "📖",
            category: .readingList,
            urlSchemeOrIdentifier: url.absoluteString,
            durationEstimateMinutes: max(1, estimatedMinutes),
            isEnabled: true,
            priority: 0
        )
        alternatives.insert(newAlternative, at: 0)
        repository.saveHealthyAlternatives(alternatives)

        NotificationCenter.default.post(name: CrossProcessNotification.sharedStateDidChange, object: url)
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}

private struct ReadingListShareCardView: View {
    @State private var title: String
    @State private var estimatedMinutes: Int = 5
    @State private var savedBanner = false

    let url: URL?
    let onSave: (String, Int) -> Void
    let onCancel: () -> Void

    private let sakuraPink = Color(red: 0.898, green: 0.361, blue: 0.541)
    private let oneSecCyan = Color(red: 0.322, green: 0.839, blue: 0.922)

    init(
        initialTitle: String,
        url: URL?,
        onSave: @escaping (String, Int) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _title = State(initialValue: initialTitle)
        self.url = url
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Button(L10n.tr("common.cancel", defaultValue: "Cancel"), action: onCancel)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("one sec × Sakura")
                        .font(.headline)
                        .foregroundStyle(sakuraPink)
                    Spacer()
                    Button(L10n.tr("common.save", defaultValue: "Save")) {
                        savedBanner = true
                        onSave(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? (url?.host ?? "Saved Link") : title, estimatedMinutes)
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(oneSecCyan)
                    .disabled(url == nil)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.tr("healthy.category.readingList", defaultValue: "Reading List"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    TextField("Title", text: $title)
                        .textFieldStyle(.roundedBorder)

                    if let url {
                        Text(url.absoluteString)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    } else {
                        Text("No web URL detected in shared item.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    Stepper("Estimated read: \(estimatedMinutes) min", value: $estimatedMinutes, in: 1...120)
                        .font(.subheadline)
                }

                if savedBanner {
                    Label("Saved to Healthy Alternatives", systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.green)
                }
            }
            .padding(20)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 20)
        }
    }
}
