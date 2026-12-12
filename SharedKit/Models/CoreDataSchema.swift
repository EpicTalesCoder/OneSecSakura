import CoreData
import Foundation

// MARK: - CoreData Entity Names

public enum CoreDataEntityName: String, CaseIterable, Sendable {
    case appSettings = "AppSettings"
    case appOpenAttemptsSummary = "AppOpenAttemptsSummary"
    case emojiIntentionMatch = "EmojiIntentionMatch"
    case journalEntry = "JournalEntry"
    case moodEntry = "MoodEntry"
    case trackEntry = "TrackEntry"
    case stickyNote = "StickyNote"
    case scan = "Scan"
    case readingListItem = "ReadingListItem"
    case contact = "Contact"
    case eventList = "EventList"
    case photoAlbum = "PhotoAlbum"
    case photoInterventionAsset = "PhotoInterventionAsset"
    case suggestedApp = "SuggestedApp"
    case suggestedActivity = "SuggestedActivity"
    case webViewInterventionURL = "WebViewInterventionURL"
}

// MARK: - 1. AppSettings

@objc(CDAppSettings)
public final class CDAppSettings: NSManagedObject, Identifiable {
    @NSManaged public var appIdentifier: String?
    @NSManaged public var macOSBundleId: String?
    @NSManaged public var enableStateOnThisApp: String?
    @NSManaged public var enableStateOnThisWebsite: String?
    @NSManaged public var allowedUsageCountPerDay: Int64
    @NSManaged public var customInterventionDuration: Double
    @NSManaged public var customBreathingPhrases: [String]?
    @NSManaged public var reInterventionPostCount: Int64
    @NSManaged public var reInterventionTimeInterval: Double
    @NSManaged public var additionalHostingUrls: [URL]?
    @NSManaged public var additionalAllowHostingUrls: [URL]?
    @NSManaged public var enableMoneyCoachIntervention: Bool
    @NSManaged public var isHidden: Bool

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDAppSettings> {
        NSFetchRequest<CDAppSettings>(entityName: CoreDataEntityName.appSettings.rawValue)
    }
}

// MARK: - 2. AppOpenAttemptsSummary

@objc(CDAppOpenAttemptsSummary)
public final class CDAppOpenAttemptsSummary: NSManagedObject, Identifiable {
    @NSManaged public var appIdentifier: String?
    @NSManaged public var originatingDevice: UUID?
    @NSManaged public var startDate: Date?
    @NSManaged public var endDate: Date?
    @NSManaged public var attemptCount: Int32
    @NSManaged public var continueToConsumeCount: Int32

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDAppOpenAttemptsSummary> {
        NSFetchRequest<CDAppOpenAttemptsSummary>(entityName: CoreDataEntityName.appOpenAttemptsSummary.rawValue)
    }
}

// MARK: - 3. EmojiIntentionMatch

@objc(CDEmojiIntentionMatch)
public final class CDEmojiIntentionMatch: NSManagedObject, Identifiable {
    @NSManaged public var intentionString: String?
    @NSManaged public var assignedEmoji: String?
    @NSManaged public var originatingAppIdentifier: String?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDEmojiIntentionMatch> {
        NSFetchRequest<CDEmojiIntentionMatch>(entityName: CoreDataEntityName.emojiIntentionMatch.rawValue)
    }
}

// MARK: - 4. JournalEntry

@objc(CDJournalEntry)
public final class CDJournalEntry: NSManagedObject, Identifiable {
    @NSManaged public var type: String?
    @NSManaged public var text: String?
    @NSManaged public var prompts: [String]?
    @NSManaged public var textsForPrompts: [String]?
    @NSManaged public var selectedEmotions: [String]?
    @NSManaged public var creationDate: Date?
    @NSManaged public var lastEditDate: Date?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDJournalEntry> {
        NSFetchRequest<CDJournalEntry>(entityName: CoreDataEntityName.journalEntry.rawValue)
    }
}

// MARK: - 5. MoodEntry

@objc(CDMoodEntry)
public final class CDMoodEntry: NSManagedObject, Identifiable {
    @NSManaged public var assignedDate: Date?
    @NSManaged public var emoji: String?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDMoodEntry> {
        NSFetchRequest<CDMoodEntry>(entityName: CoreDataEntityName.moodEntry.rawValue)
    }
}

// MARK: - 6. TrackEntry

@objc(CDTrackEntry)
public final class CDTrackEntry: NSManagedObject, Identifiable {
    @NSManaged public var assignedDate: Date?
    @NSManaged public var emoji: [String]?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDTrackEntry> {
        NSFetchRequest<CDTrackEntry>(entityName: CoreDataEntityName.trackEntry.rawValue)
    }
}

// MARK: - 7. StickyNote

@objc(CDStickyNote)
public final class CDStickyNote: NSManagedObject, Identifiable {
    @NSManaged public var assignedDate: Date?
    @NSManaged public var text: String?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDStickyNote> {
        NSFetchRequest<CDStickyNote>(entityName: CoreDataEntityName.stickyNote.rawValue)
    }
}

// MARK: - 8. Scan

@objc(CDScan)
public final class CDScan: NSManagedObject, Identifiable {
    @NSManaged public var assignedDate: Date?
    @NSManaged public var images: [Data]?
    /// Matches exact attribute name `transscription` in one sec 6.1.6 `.mom`.
    @NSManaged public var transscription: [String]?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDScan> {
        NSFetchRequest<CDScan>(entityName: CoreDataEntityName.scan.rawValue)
    }
}

// MARK: - 9. ReadingListItem

@objc(CDReadingListItem)
public final class CDReadingListItem: NSManagedObject, Identifiable {
    @NSManaged public var title: String?
    @NSManaged public var url: URL?
    @NSManaged public var addedDate: Date?
    @NSManaged public var readDate: Date?
    @NSManaged public var readingDurationEstimate: Double

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDReadingListItem> {
        NSFetchRequest<CDReadingListItem>(entityName: CoreDataEntityName.readingListItem.rawValue)
    }
}

// MARK: - 10. Contact

@objc(CDContact)
public final class CDContact: NSManagedObject, Identifiable {
    @NSManaged public var identifier: String?
    @NSManaged public var givenName: String?
    @NSManaged public var familyName: String?
    @NSManaged public var nickname: String?
    @NSManaged public var birthday: String?
    @NSManaged public var image: Data?
    @NSManaged public var phoneNumbers: [String]?
    @NSManaged public var emailAddresses: [String]?
    @NSManaged public var postalAddresses: [String]?
    @NSManaged public var preferredPhoneNumber: String?
    @NSManaged public var preferredEmail: String?
    @NSManaged public var preferredPostalAddress: String?
    @NSManaged public var suggestToCall: Bool
    @NSManaged public var suggestToText: Bool
    @NSManaged public var priority: Int16

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDContact> {
        NSFetchRequest<CDContact>(entityName: CoreDataEntityName.contact.rawValue)
    }
}

// MARK: - 11. EventList

@objc(CDEventList)
public final class CDEventList: NSManagedObject, Identifiable {
    @NSManaged public var identifier: String?
    @NSManaged public var title: String?
    @NSManaged public var type: String?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDEventList> {
        NSFetchRequest<CDEventList>(entityName: CoreDataEntityName.eventList.rawValue)
    }
}

// MARK: - 12. PhotoAlbum

@objc(CDPhotoAlbum)
public final class CDPhotoAlbum: NSManagedObject, Identifiable {
    @NSManaged public var identifier: String?
    @NSManaged public var title: String?
    @NSManaged public var systemIconName: String?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDPhotoAlbum> {
        NSFetchRequest<CDPhotoAlbum>(entityName: CoreDataEntityName.photoAlbum.rawValue)
    }
}

// MARK: - 13. PhotoInterventionAsset

@objc(CDPhotoInterventionAsset)
public final class CDPhotoInterventionAsset: NSManagedObject, Identifiable {
    @NSManaged public var image: Data?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDPhotoInterventionAsset> {
        NSFetchRequest<CDPhotoInterventionAsset>(entityName: CoreDataEntityName.photoInterventionAsset.rawValue)
    }
}

// MARK: - 14. SuggestedApp

@objc(CDSuggestedApp)
public final class CDSuggestedApp: NSManagedObject, Identifiable {
    @NSManaged public var identifier: String?
    @NSManaged public var name: String?
    @NSManaged public var emoji: String?
    @NSManaged public var urlScheme: URL?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDSuggestedApp> {
        NSFetchRequest<CDSuggestedApp>(entityName: CoreDataEntityName.suggestedApp.rawValue)
    }
}

// MARK: - 15. SuggestedActivity

@objc(CDSuggestedActivity)
public final class CDSuggestedActivity: NSManagedObject, Identifiable {
    @NSManaged public var title: String?
    @NSManaged public var emoji: String?
    @NSManaged public var assignedSuggestionType: String?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDSuggestedActivity> {
        NSFetchRequest<CDSuggestedActivity>(entityName: CoreDataEntityName.suggestedActivity.rawValue)
    }
}

// MARK: - 16. WebViewInterventionURL

@objc(CDWebViewInterventionURL)
public final class CDWebViewInterventionURL: NSManagedObject, Identifiable {
    @NSManaged public var url: URL?

    @nonobjc public class func fetchRequest() -> NSFetchRequest<CDWebViewInterventionURL> {
        NSFetchRequest<CDWebViewInterventionURL>(entityName: CoreDataEntityName.webViewInterventionURL.rawValue)
    }
}

// MARK: - Programmatic NSManagedObjectModel Builder

public enum CoreDataSchema {
    public static let modelName = "OneSecModel"

    public static func loadManagedObjectModel(bundle: Bundle = .main) -> NSManagedObjectModel {
        if let momdURL = bundle.url(forResource: modelName, withExtension: "momd"),
           let compiledModel = NSManagedObjectModel(contentsOf: momdURL) {
            return compiledModel
        }
        return makeManagedObjectModel()
    }

    public static func makeManagedObjectModel() -> NSManagedObjectModel {
        let model = NSManagedObjectModel()
        model.entities = [
            makeAppSettingsEntity(),
            makeAppOpenAttemptsSummaryEntity(),
            makeEmojiIntentionMatchEntity(),
            makeJournalEntryEntity(),
            makeMoodEntryEntity(),
            makeTrackEntryEntity(),
            makeStickyNoteEntity(),
            makeScanEntity(),
            makeReadingListItemEntity(),
            makeContactEntity(),
            makeEventListEntity(),
            makePhotoAlbumEntity(),
            makePhotoInterventionAssetEntity(),
            makeSuggestedAppEntity(),
            makeSuggestedActivityEntity(),
            makeWebViewInterventionURLEntity()
        ]
        return model
    }

    private static func attribute(
        _ name: String,
        type: NSAttributeType,
        optional: Bool = true,
        defaultValue: Any? = nil,
        allowsExternalBinaryDataStorage: Bool = false,
        transformableClassName: String? = nil
    ) -> NSAttributeDescription {
        let attr = NSAttributeDescription()
        attr.name = name
        attr.attributeType = type
        attr.isOptional = optional
        attr.defaultValue = defaultValue
        attr.allowsExternalBinaryDataStorage = allowsExternalBinaryDataStorage
        if type == .transformableAttributeType {
            attr.valueTransformerName = NSValueTransformerName.secureUnarchiveFromDataTransformerName.rawValue
            attr.attributeValueClassName = transformableClassName ?? "NSArray"
        }
        return attr
    }

    private static func entity(
        _ name: CoreDataEntityName,
        representedClass: AnyClass,
        attributes: [NSAttributeDescription]
    ) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name.rawValue
        entity.managedObjectClassName = NSStringFromClass(representedClass)
        entity.properties = attributes
        return entity
    }

    private static func makeAppSettingsEntity() -> NSEntityDescription {
        entity(.appSettings, representedClass: CDAppSettings.self, attributes: [
            attribute("appIdentifier", type: .stringAttributeType),
            attribute("macOSBundleId", type: .stringAttributeType),
            attribute("enableStateOnThisApp", type: .stringAttributeType, defaultValue: "unknown"),
            attribute("enableStateOnThisWebsite", type: .stringAttributeType, defaultValue: "unknown"),
            attribute("allowedUsageCountPerDay", type: .integer64AttributeType, defaultValue: Int64(0)),
            attribute("customInterventionDuration", type: .doubleAttributeType, defaultValue: Double(-1.0)),
            attribute("customBreathingPhrases", type: .transformableAttributeType),
            attribute("reInterventionPostCount", type: .integer64AttributeType, defaultValue: Int64(0)),
            attribute("reInterventionTimeInterval", type: .doubleAttributeType, defaultValue: Double(0.0)),
            attribute("additionalHostingUrls", type: .transformableAttributeType),
            attribute("additionalAllowHostingUrls", type: .transformableAttributeType),
            attribute("enableMoneyCoachIntervention", type: .booleanAttributeType, defaultValue: false),
            attribute("isHidden", type: .booleanAttributeType, defaultValue: false)
        ])
    }

    private static func makeAppOpenAttemptsSummaryEntity() -> NSEntityDescription {
        entity(.appOpenAttemptsSummary, representedClass: CDAppOpenAttemptsSummary.self, attributes: [
            attribute("appIdentifier", type: .stringAttributeType),
            attribute("originatingDevice", type: .UUIDAttributeType),
            attribute("startDate", type: .dateAttributeType),
            attribute("endDate", type: .dateAttributeType),
            attribute("attemptCount", type: .integer32AttributeType, defaultValue: Int32(0)),
            attribute("continueToConsumeCount", type: .integer32AttributeType, defaultValue: Int32(0))
        ])
    }

    private static func makeEmojiIntentionMatchEntity() -> NSEntityDescription {
        entity(.emojiIntentionMatch, representedClass: CDEmojiIntentionMatch.self, attributes: [
            attribute("intentionString", type: .stringAttributeType),
            attribute("assignedEmoji", type: .stringAttributeType),
            attribute("originatingAppIdentifier", type: .stringAttributeType)
        ])
    }

    private static func makeJournalEntryEntity() -> NSEntityDescription {
        entity(.journalEntry, representedClass: CDJournalEntry.self, attributes: [
            attribute("type", type: .stringAttributeType),
            attribute("text", type: .stringAttributeType),
            attribute("prompts", type: .transformableAttributeType),
            attribute("textsForPrompts", type: .transformableAttributeType),
            attribute("selectedEmotions", type: .transformableAttributeType),
            attribute("creationDate", type: .dateAttributeType),
            attribute("lastEditDate", type: .dateAttributeType)
        ])
    }

    private static func makeMoodEntryEntity() -> NSEntityDescription {
        entity(.moodEntry, representedClass: CDMoodEntry.self, attributes: [
            attribute("assignedDate", type: .dateAttributeType),
            attribute("emoji", type: .stringAttributeType)
        ])
    }

    private static func makeTrackEntryEntity() -> NSEntityDescription {
        entity(.trackEntry, representedClass: CDTrackEntry.self, attributes: [
            attribute("assignedDate", type: .dateAttributeType),
            attribute("emoji", type: .transformableAttributeType)
        ])
    }

    private static func makeStickyNoteEntity() -> NSEntityDescription {
        entity(.stickyNote, representedClass: CDStickyNote.self, attributes: [
            attribute("assignedDate", type: .dateAttributeType),
            attribute("text", type: .stringAttributeType)
        ])
    }

    private static func makeScanEntity() -> NSEntityDescription {
        entity(.scan, representedClass: CDScan.self, attributes: [
            attribute("assignedDate", type: .dateAttributeType),
            attribute("images", type: .transformableAttributeType),
            attribute("transscription", type: .transformableAttributeType)
        ])
    }

    private static func makeReadingListItemEntity() -> NSEntityDescription {
        entity(.readingListItem, representedClass: CDReadingListItem.self, attributes: [
            attribute("title", type: .stringAttributeType),
            attribute("url", type: .URIAttributeType),
            attribute("addedDate", type: .dateAttributeType),
            attribute("readDate", type: .dateAttributeType),
            attribute("readingDurationEstimate", type: .doubleAttributeType, defaultValue: Double(0.0))
        ])
    }

    private static func makeContactEntity() -> NSEntityDescription {
        entity(.contact, representedClass: CDContact.self, attributes: [
            attribute("identifier", type: .stringAttributeType),
            attribute("givenName", type: .stringAttributeType),
            attribute("familyName", type: .stringAttributeType),
            attribute("nickname", type: .stringAttributeType),
            attribute("birthday", type: .stringAttributeType),
            attribute("image", type: .binaryDataAttributeType, allowsExternalBinaryDataStorage: true),
            attribute("phoneNumbers", type: .transformableAttributeType),
            attribute("emailAddresses", type: .transformableAttributeType),
            attribute("postalAddresses", type: .transformableAttributeType),
            attribute("preferredPhoneNumber", type: .stringAttributeType),
            attribute("preferredEmail", type: .stringAttributeType),
            attribute("preferredPostalAddress", type: .stringAttributeType),
            attribute("suggestToCall", type: .booleanAttributeType, defaultValue: true),
            attribute("suggestToText", type: .booleanAttributeType, defaultValue: true),
            attribute("priority", type: .integer16AttributeType, defaultValue: Int16(0))
        ])
    }

    private static func makeEventListEntity() -> NSEntityDescription {
        entity(.eventList, representedClass: CDEventList.self, attributes: [
            attribute("identifier", type: .stringAttributeType),
            attribute("title", type: .stringAttributeType),
            attribute("type", type: .stringAttributeType)
        ])
    }

    private static func makePhotoAlbumEntity() -> NSEntityDescription {
        entity(.photoAlbum, representedClass: CDPhotoAlbum.self, attributes: [
            attribute("identifier", type: .stringAttributeType),
            attribute("title", type: .stringAttributeType),
            attribute("systemIconName", type: .stringAttributeType)
        ])
    }

    private static func makePhotoInterventionAssetEntity() -> NSEntityDescription {
        entity(.photoInterventionAsset, representedClass: CDPhotoInterventionAsset.self, attributes: [
            attribute("image", type: .binaryDataAttributeType, allowsExternalBinaryDataStorage: true)
        ])
    }

    private static func makeSuggestedAppEntity() -> NSEntityDescription {
        entity(.suggestedApp, representedClass: CDSuggestedApp.self, attributes: [
            attribute("identifier", type: .stringAttributeType),
            attribute("name", type: .stringAttributeType),
            attribute("emoji", type: .stringAttributeType),
            attribute("urlScheme", type: .URIAttributeType)
        ])
    }

    private static func makeSuggestedActivityEntity() -> NSEntityDescription {
        entity(.suggestedActivity, representedClass: CDSuggestedActivity.self, attributes: [
            attribute("title", type: .stringAttributeType),
            attribute("emoji", type: .stringAttributeType),
            attribute("assignedSuggestionType", type: .stringAttributeType)
        ])
    }

    private static func makeWebViewInterventionURLEntity() -> NSEntityDescription {
        entity(.webViewInterventionURL, representedClass: CDWebViewInterventionURL.self, attributes: [
            attribute("url", type: .URIAttributeType)
        ])
    }
}

// MARK: - PersistenceController (CoreData + CloudKit + App Group SQLite)

public final class PersistenceController: @unchecked Sendable {
    public static let shared = PersistenceController()

    public static let preview: PersistenceController = {
        let controller = PersistenceController(inMemory: true, enableCloudKit: false)
        seedPreviewData(into: controller.container.viewContext)
        return controller
    }()

    public let container: NSPersistentContainer
    public let storeURL: URL
    public let isInMemory: Bool

    public var viewContext: NSManagedObjectContext {
        container.viewContext
    }

    public init(
        inMemory: Bool = false,
        enableCloudKit: Bool = true,
        cloudKitContainerIdentifier: String = CloudKitContainerID.primary,
        bundle: Bundle = .main
    ) {
        self.isInMemory = inMemory

        let model = CoreDataSchema.loadManagedObjectModel(bundle: bundle)
        let resolvedURL = Self.resolveStoreURL(inMemory: inMemory)
        self.storeURL = resolvedURL

        let useCloudKit = !inMemory
            && enableCloudKit
            && Self.isCloudKitAvailableInCurrentProcess()

        if useCloudKit {
            let cloudContainer = NSPersistentCloudKitContainer(name: CoreDataSchema.modelName, managedObjectModel: model)
            let description = NSPersistentStoreDescription(url: resolvedURL)
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: cloudKitContainerIdentifier
            )
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
            cloudContainer.persistentStoreDescriptions = [description]
            self.container = cloudContainer
        } else {
            let localContainer = NSPersistentContainer(name: CoreDataSchema.modelName, managedObjectModel: model)
            let description = NSPersistentStoreDescription(url: resolvedURL)
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
            localContainer.persistentStoreDescriptions = [description]
            self.container = localContainer
        }

        container.loadPersistentStores { _, error in
            if let error {
                #if DEBUG
                print("[PersistenceController] Failed to load store at \(resolvedURL): \(error.localizedDescription)")
                #endif
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        container.viewContext.name = "OneSecSakura.ViewContext"
    }

    public func newBackgroundContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        context.automaticallyMergesChangesFromParent = true
        return context
    }

    @discardableResult
    public func saveContextIfNeeded(_ context: NSManagedObjectContext? = nil) throws -> Bool {
        let target = context ?? container.viewContext
        guard target.hasChanges else { return false }
        try target.save()
        return true
    }

    public static func isCloudKitAvailableInCurrentProcess() -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        guard Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil else {
            return false
        }
        return FileManager.default.ubiquityIdentityToken != nil
        #endif
    }

    private static func resolveStoreURL(inMemory: Bool) -> URL {
        if inMemory {
            return URL(fileURLWithPath: "/dev/null")
        }

        if let groupURL = AppGroupID.primary.containerURL {
            return groupURL.appendingPathComponent(AppGroupFile.coreDataStoreFilename)
        }

        let fallbackBase = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: fallbackBase, withIntermediateDirectories: true)
        return fallbackBase.appendingPathComponent(AppGroupFile.coreDataStoreFilename)
    }

    public static func seedPreviewData(into context: NSManagedObjectContext) {
        let now = Date()

        let instagram = CDAppSettings(context: context)
        instagram.appIdentifier = "com.burbn.instagram"
        instagram.enableStateOnThisApp = "immediate"
        instagram.customInterventionDuration = 6.0
        instagram.reInterventionTimeInterval = 300.0
        instagram.customBreathingPhrases = ["Take a deep breath with Mèo Sakura", "Is this how you want to spend now?"]

        let summary = CDAppOpenAttemptsSummary(context: context)
        summary.appIdentifier = "com.burbn.instagram"
        summary.originatingDevice = UUID()
        summary.startDate = Calendar.current.startOfDay(for: now)
        summary.endDate = now
        summary.attemptCount = 14
        summary.continueToConsumeCount = 4

        let intention = CDEmojiIntentionMatch(context: context)
        intention.originatingAppIdentifier = "com.burbn.instagram"
        intention.assignedEmoji = "💬"
        intention.intentionString = "Reply to friend"

        let journal = CDJournalEntry(context: context)
        journal.type = "morning"
        journal.prompts = ["What would make today feel peaceful?"]
        journal.textsForPrompts = ["Finishing deep work before noon and taking a walk."]
        journal.selectedEmotions = ["Peaceful", "Focused"]
        journal.creationDate = now
        journal.lastEditDate = now

        let mood = CDMoodEntry(context: context)
        mood.assignedDate = now
        mood.emoji = "🌸"

        let activity = CDSuggestedActivity(context: context)
        activity.title = "Brew warm tea & stretch"
        activity.emoji = "🍵"
        activity.assignedSuggestionType = "wellbeing"

        let reading = CDReadingListItem(context: context)
        reading.title = "Mindful Attention Habits"
        reading.url = URL(string: "https://one-sec.app")
        reading.addedDate = now
        reading.readingDurationEstimate = 240

        try? context.save()
    }
}
