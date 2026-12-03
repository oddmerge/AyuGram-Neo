import Foundation

public enum AyuGramPluginSendDecision {
    case keep
    case replace(String)
    case cancel
}

/// Where the message pipeline asks the plugins about the text it is about to send. The plugin manager installs
/// the handlers once; the pipeline reads them from whatever thread it happens to run on.
public enum AyuGramPluginHooks {
    public typealias BeforeSend = (_ peerId: Int64, _ text: String, _ completion: @escaping (AyuGramPluginSendDecision) -> Void) -> Void

    private static let lock = NSLock()
    private static var beforeSendHandler: BeforeSend?
    private static var didSendHandler: ((Int64, String) -> Void)?

    /// Asks the plugins what to do with a text. The answer may come from any thread, and nothing waits for it.
    public static var beforeSend: BeforeSend? {
        get {
            AyuGramPluginHooks.lock.lock()
            defer {
                AyuGramPluginHooks.lock.unlock()
            }
            return AyuGramPluginHooks.beforeSendHandler
        }
        set {
            AyuGramPluginHooks.lock.lock()
            AyuGramPluginHooks.beforeSendHandler = newValue
            AyuGramPluginHooks.lock.unlock()
        }
    }

    public static var didSend: ((Int64, String) -> Void)? {
        get {
            AyuGramPluginHooks.lock.lock()
            defer {
                AyuGramPluginHooks.lock.unlock()
            }
            return AyuGramPluginHooks.didSendHandler
        }
        set {
            AyuGramPluginHooks.lock.lock()
            AyuGramPluginHooks.didSendHandler = newValue
            AyuGramPluginHooks.lock.unlock()
        }
    }
}
