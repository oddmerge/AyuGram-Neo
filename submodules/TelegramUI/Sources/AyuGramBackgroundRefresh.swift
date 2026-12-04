import Foundation
import UIKit
import BackgroundTasks
import SwiftSignalKit
import TelegramCore
import AccountContext

/// The system's background refresh (BGAppRefreshTask). iOS wakes the app a few times a day, more often shortly before
/// the hours the user usually opens it, and gives it about half a minute. This build has no push (the signing profile
/// carries no aps entitlement), so this is what makes the chats current already when the app is opened. It costs
/// seconds a day. iOS does not run it in Low Power Mode or when Background App Refresh is off for the app.
final class AyuGramBackgroundRefresh {
    private final class Completion {
        var isDone = false
    }

    private let episodeId: UInt32
    private let sharedContext: Signal<SharedApplicationContext, NoError>
    private let disposable = MetaDisposable()
    private let identifier: String?

    init(episodeId: UInt32, sharedContext: Signal<SharedApplicationContext, NoError>) {
        self.episodeId = episodeId
        self.sharedContext = sharedContext
        // Taken from the Info.plist as it is: a signing service rewrites the bundle id of the app but not this list, and
        // only an identifier from the list is accepted.
        let identifiers = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        self.identifier = identifiers?.first(where: { $0.hasSuffix(".refresh") && !$0.contains("*") })
    }

    deinit {
        self.disposable.dispose()
    }

    /// Has to be called before the launch of the app finishes.
    func register() {
        guard let identifier = self.identifier else {
            Logger.shared.log("App \(self.episodeId)", "Background refresh: no permitted identifier in Info.plist")
            return
        }
        let episodeId = self.episodeId
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: DispatchQueue.main, launchHandler: { [weak self] task in
            guard let self, let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.run(refreshTask)
        })
        Logger.shared.log("App \(episodeId)", "Background refresh: registered \(identifier): \(registered)")
    }

    /// Asks iOS for the next refresh. It decides the time; the date is only the earliest it may be.
    func schedule() {
        guard let identifier = self.identifier else {
            return
        }
        let episodeId = self.episodeId
        BGTaskScheduler.shared.getPendingTaskRequests(completionHandler: { requests in
            if requests.contains(where: { $0.identifier == identifier }) {
                return
            }
            let request = BGAppRefreshTaskRequest(identifier: identifier)
            request.earliestBeginDate = Date(timeIntervalSinceNow: 15.0 * 60.0)
            do {
                try BGTaskScheduler.shared.submit(request)
            } catch let error {
                Logger.shared.log("App \(episodeId)", "Background refresh: not scheduled: \(error)")
            }
        })
    }

    private func run(_ task: BGAppRefreshTask) {
        let episodeId = self.episodeId
        Logger.shared.log("App \(episodeId)", "Background refresh: started")
        // The next one is requested at once, so the chain goes on even if this run is cut short.
        self.schedule()

        let completion = Completion()
        let finish: (Bool) -> Void = { success in
            if completion.isDone {
                return
            }
            completion.isDone = true
            Logger.shared.log("App \(episodeId)", "Background refresh: finished (success: \(success))")
            task.setTaskCompleted(success: success)
        }
        let disposable = self.disposable
        task.expirationHandler = {
            Queue.mainQueue().async {
                disposable.set(nil)
                finish(false)
            }
        }
        disposable.set((self.sharedContext
        |> take(1)
        |> deliverOnMainQueue).start(next: { sharedApplicationContext in
            let accounts = sharedApplicationContext.sharedContext.activeAccountContexts
            |> map { _, accounts, _ -> [Account] in
                return accounts.map { $0.1.account }
            }
            sharedApplicationContext.wakeupManager.ayuRunRefresh(accounts: accounts, timeout: 20.0, completion: {
                finish(true)
            })
        }))
    }
}
