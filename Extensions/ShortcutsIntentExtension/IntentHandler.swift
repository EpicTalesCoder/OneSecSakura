import Foundation
import Intents

/// SiriKit Intents Extension principal class (`com.apple.intents-service`).
/// Modern AppIntents (`CloseAppIntent`, `OneSecIntent`, `OneSecFocusSessionIntent`,
/// `ResolveTargetAppIntent`, `ExportDataIntent`) are discovered automatically alongside `IntentHandler`.
public final class IntentHandler: INExtension {
    public override func handler(for intent: INIntent) -> Any {
        self
    }
}
