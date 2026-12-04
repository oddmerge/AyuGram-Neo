import Foundation
import SwiftSignalKit
import TelegramCore

/// Brings the accounts that are not on screen up to date when the app opens, without keeping anything alive.
///
/// The original gets this from push. This build has none (the signing profile carries no aps entitlement), and an
/// account that is not the active one holds no connection, so its chats and counters would stay stale until the user
/// switched to it. Here the active account goes first. The other accounts connect once it is current (or after a
/// short wait), stay until they are current too, and go back to sleep. Nothing runs while the app is closed.
final class AyuGramCatchUp {
    private static let primaryWait: Double = 4.0
    private static let minimumHold: Double = 1.5
    private static let maximumHold: Double = 12.0
    private static let repeatInterval: Double = 15.0

    private let idsPromise = ValuePromise<Set<AccountRecordId>>(Set(), ignoreRepeated: true)
    private var ids = Set<AccountRecordId>() {
        didSet {
            self.idsPromise.set(self.ids)
        }
    }
    private var running: [AccountRecordId: Disposable] = [:]
    private var handled = Set<AccountRecordId>()
    private var lastFinished: [AccountRecordId: Double] = [:]
    private var isOpen = false

    /// The accounts that hold a connection for a catch-up right now.
    var accountIds: Signal<Set<AccountRecordId>, NoError> {
        return self.idsPromise.get()
    }

    deinit {
        for disposable in self.running.values {
            disposable.dispose()
        }
    }

    /// Fires once the account is connected and has applied the updates it missed. Not before `hold` seconds from now,
    /// so a state left over from before the connection was resumed is not taken for the real one.
    static func settled(account: Account, hold: Double) -> Signal<Void, NoError> {
        let online = account.networkState
        |> filter { state -> Bool in
            if case .online = state {
                return true
            }
            return false
        }
        |> take(1)
        |> map { _ -> Void in
            return Void()
        }
        if hold <= 0.0 {
            return online
        }
        return Signal<Void, NoError>.single(Void())
        |> delay(hold, queue: Queue.mainQueue())
        |> mapToSignal { _ -> Signal<Void, NoError> in
            return online
        }
    }

    /// Main queue. Called whenever the account list or the foreground state changes.
    func update(accounts: [(account: Account, isPrimary: Bool)], inForeground: Bool) {
        assert(Queue.mainQueue().isCurrent())

        if !inForeground {
            if self.isOpen {
                self.isOpen = false
                self.cancelAll()
            }
            return
        }
        if !self.isOpen {
            self.isOpen = true
            self.handled.removeAll()
        }

        let currentIds = Set(accounts.map { $0.account.id })
        for id in Array(self.running.keys) where !currentIds.contains(id) {
            self.cancel(id)
        }

        guard let primary = accounts.first(where: { $0.isPrimary })?.account else {
            return
        }
        // The active account is live, so it is current by itself.
        self.handled.insert(primary.id)
        self.cancel(primary.id)

        for (account, isPrimary) in accounts where !isPrimary {
            if self.handled.contains(account.id) {
                continue
            }
            self.handled.insert(account.id)
            if let last = self.lastFinished[account.id], CFAbsoluteTimeGetCurrent() - last < AyuGramCatchUp.repeatInterval {
                continue
            }
            self.start(account: account, primary: primary)
        }
    }

    private func start(account: Account, primary: Account) {
        let id = account.id
        let primaryCurrent = AyuGramCatchUp.settled(account: primary, hold: 0.0)
        |> timeout(AyuGramCatchUp.primaryWait, queue: Queue.mainQueue(), alternate: Signal<Void, NoError>.single(Void()))
        |> take(1)
        |> deliverOnMainQueue

        self.running[id]?.dispose()
        self.running[id] = primaryCurrent.start(next: { [weak self] _ in
            guard let self else {
                return
            }
            // The account is awake from here until it is current.
            self.ids.insert(id)
            let current = AyuGramCatchUp.settled(account: account, hold: AyuGramCatchUp.minimumHold)
            |> timeout(AyuGramCatchUp.maximumHold, queue: Queue.mainQueue(), alternate: Signal<Void, NoError>.single(Void()))
            |> take(1)
            |> deliverOnMainQueue
            self.running[id] = current.start(next: { [weak self] _ in
                guard let self else {
                    return
                }
                self.running[id] = nil
                self.ids.remove(id)
                self.lastFinished[id] = CFAbsoluteTimeGetCurrent()
            })
        })
    }

    private func cancel(_ id: AccountRecordId) {
        self.running.removeValue(forKey: id)?.dispose()
        self.ids.remove(id)
    }

    private func cancelAll() {
        for id in Array(self.running.keys) {
            self.cancel(id)
        }
        self.ids.removeAll()
    }
}
