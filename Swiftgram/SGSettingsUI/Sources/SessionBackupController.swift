import Foundation
import UIKit
import UndoUI
import AccountContext
import TelegramCore
import Postbox
import Display
import SwiftSignalKit
import TelegramPresentationData
import PresentationDataUtils
import SGSimpleSettings
import SGLogging
import SGKeychainBackupManager
import SGStrings

// Copies of the logged-in accounts live in the Keychain, which outlives the app. They are made by themselves whenever
// an account is added or changes, and brought back at the next launch when the app starts with no account at all: that
// is what happens after deleting the app and installing it again.

struct SessionBackup: Codable {
    var name: String? = nil
    var date: Date = Date()
    let accountRecord: AccountRecord<TelegramAccountManagerTypes.Attribute>

    var peerIdInternal: Int64 {
        return ayuRecordPeerId(self.accountRecord)
    }

    var userId: Int64 {
        return PeerId(peerIdInternal).id._internalGetInt64Value()
    }
}

/// Whether copies are made by themselves. On unless the person turned it off.
enum AyuGramSessionBackupSettings {
    static let didChange = Notification.Name("AyuGram.SessionBackup.didChange")
    private static let key = "ayuGram.sessionBackup.automatic"

    static var isAutomatic: Bool {
        get {
            return UserDefaults.standard.object(forKey: AyuGramSessionBackupSettings.key) as? Bool ?? true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: AyuGramSessionBackupSettings.key)
            NotificationCenter.default.post(name: AyuGramSessionBackupSettings.didChange, object: nil)
        }
    }
}

// MARK: - Records

private func ayuRecordPeerId(_ record: AccountRecord<TelegramAccountManagerTypes.Attribute>) -> Int64 {
    for attribute in record.attributes {
        if case let .backupData(backupData) = attribute {
            return backupData.data?.peerId ?? 0
        }
    }
    return 0
}

private func ayuRecordIsLoggedOut(_ record: AccountRecord<TelegramAccountManagerTypes.Attribute>) -> Bool {
    for attribute in record.attributes {
        if case .loggedOut = attribute {
            return true
        }
    }
    return false
}

/// The people who are logged in right now, by internal peer id.
private func ayuLivePeerIds(_ view: AccountRecordsView<TelegramAccountManagerTypes>) -> Set<Int64> {
    var result = Set<Int64>()
    for record in view.records where !ayuRecordIsLoggedOut(record) {
        let peerId = ayuRecordPeerId(record)
        if peerId != 0 {
            result.insert(peerId)
        }
    }
    return result
}

/// The copies in the Keychain, newest first, one per person (an old install may have left a second one).
func getBackedSessions() -> [SessionBackup] {
    var newest: [Int64: SessionBackup] = [:]
    do {
        for data in try KeychainBackupManager.shared.getAllSessons() {
            do {
                let backup = try JSONDecoder().decode(SessionBackup.self, from: data)
                if let known = newest[backup.peerIdInternal], known.date >= backup.date {
                    continue
                }
                newest[backup.peerIdInternal] = backup
            } catch let e {
                SGLogger.shared.log("SessionBackup", "IMPORT ERROR: \(e)")
            }
        }
    } catch let e {
        SGLogger.shared.log("SessionBackup", "Error getting all sessions: \(e)")
    }
    return newest.values.sorted { $0.date > $1.date }
}

/// Writes a copy of every logged-in account and returns who they are. A copy that did not change is not written again.
@discardableResult
private func ayuBackupSessions(_ view: AccountRecordsView<TelegramAccountManagerTypes>, accountsWithInfo: [AccountWithInfo], written: inout [Int64: Data], names: [Int64: String], force: Bool) -> Set<Int64> {
    var live = Set<Int64>()
    for record in view.records where !ayuRecordIsLoggedOut(record) {
        let peerId = ayuRecordPeerId(record)
        if peerId == 0 {
            continue
        }
        live.insert(peerId)
        var backupName: String? = names[peerId]
        if let accountWithInfo = accountsWithInfo.first(where: { $0.peer.id == PeerId(peerId) }) {
            if let username = accountWithInfo.peer.addressName {
                backupName = "@\(username)"
            } else {
                backupName = accountWithInfo.peer.debugDisplayTitle
            }
        }
        do {
            let recordData = try JSONEncoder().encode(record)
            if !force && written[peerId] == recordData {
                continue
            }
            let backup = SessionBackup(name: backupName, accountRecord: record)
            try KeychainBackupManager.shared.saveSession(id: "\(peerId)", try JSONEncoder().encode(backup))
            written[peerId] = recordData
        } catch let e {
            SGLogger.shared.log("SessionBackup", "BACKUP ERROR: \(e)")
        }
    }
    return live
}

// MARK: - Restoring

/// Adds the accounts that are in the Keychain and not in the app. Returns how many came back; `onMain` says on which
/// queue it answers (the launch path cannot wait for the main queue).
private func ayuRestoreSessions(accountManager: AccountManager<TelegramAccountManagerTypes>, onMain: Bool, completion: @escaping (Int) -> Void) {
    let backups = getBackedSessions()
    var signal = accountManager.transaction { transaction -> Int in
        let records = transaction.getRecords()
        var present = Set<Int64>()
        var nextSortOrder: Int32 = 1
        for record in records {
            present.insert(ayuRecordPeerId(record))
            for attribute in record.attributes {
                if case let .sortOrder(sortOrder) = attribute {
                    nextSortOrder = max(nextSortOrder, sortOrder.order + 1)
                }
            }
        }
        var restored = 0
        for backup in backups where !present.contains(backup.peerIdInternal) {
            var attributes = backup.accountRecord.attributes
            attributes.removeAll { attribute in
                if case .sortOrder = attribute {
                    return true
                }
                return false
            }
            attributes.append(.sortOrder(AccountSortOrderAttribute(order: nextSortOrder)))
            nextSortOrder += 1
            let id = transaction.createRecord(attributes)
            SGLogger.shared.log("SessionBackup", "Restored record \(id) for \(backup.userId)")
            restored += 1
        }
        return restored
    }
    if onMain {
        signal = signal |> deliverOnMainQueue
    }
    let _ = signal.start(next: { restored in
        completion(restored)
    })
}

/// Called once at launch, right after the account manager opens. When the app has no account but the Keychain has
/// copies, they are put back before anything is drawn, so a reinstall does not end at the login screen.
public func ayuGramRestoreSessionsAtLaunch(accountManager: AccountManager<TelegramAccountManagerTypes>) {
    let view = accountManager._internalAccountRecordsSync()
    if !ayuLivePeerIds(view).isEmpty {
        return
    }
    if getBackedSessions().isEmpty {
        return
    }
    let semaphore = DispatchSemaphore(value: 0)
    ayuRestoreSessions(accountManager: accountManager, onMain: false, completion: { restored in
        SGLogger.shared.log("SessionBackup", "Restored \(restored) account(s) at launch")
        semaphore.signal()
    })
    // The transaction is quick; the limit only keeps a broken disk from holding the launch.
    let _ = semaphore.wait(timeout: .now() + 3.0)
}

// MARK: - Keeping the copies current

private final class AyuGramSessionMirror {
    static let shared = AyuGramSessionMirror()

    private var disposable: Disposable?
    private var observer: NSObjectProtocol?
    private var latest: (view: AccountRecordsView<TelegramAccountManagerTypes>, accounts: [AccountWithInfo])?
    private var scheduled = false
    /// Who was logged in during this run: only these can be taken off the Keychain, so a launch that finds the
    /// database empty never wipes the copies it is about to restore.
    private var seen = Set<Int64>()
    private var written: [Int64: Data] = [:]
    private var names: [Int64: String] = [:]

    func start(sharedContext: SharedAccountContext) {
        if self.disposable != nil {
            return
        }
        for backup in getBackedSessions() {
            if let name = backup.name {
                self.names[backup.peerIdInternal] = name
            }
        }
        let signal = combineLatest(queue: .mainQueue(), sharedContext.accountManager.accountRecords(), sharedContext.activeAccountsWithInfo)
        self.disposable = signal.start(next: { [weak self] view, infos in
            guard let self else {
                return
            }
            self.latest = (view, infos.accounts)
            self.schedule()
        })
        self.observer = NotificationCenter.default.addObserver(forName: AyuGramSessionBackupSettings.didChange, object: nil, queue: .main, using: { [weak self] _ in
            self?.schedule()
        })
    }

    /// Changes come in bursts while an account signs in, so they are collected for a moment.
    private func schedule() {
        if self.scheduled {
            return
        }
        self.scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self else {
                return
            }
            self.scheduled = false
            self.sync()
        }
    }

    private func sync() {
        guard AyuGramSessionBackupSettings.isAutomatic, let latest = self.latest else {
            return
        }
        let live = ayuBackupSessions(latest.view, accountsWithInfo: latest.accounts, written: &self.written, names: self.names, force: false)
        for peerId in self.seen.subtracting(live) {
            try? KeychainBackupManager.shared.deleteSession(for: "\(peerId)")
            self.written[peerId] = nil
        }
        self.seen = live
    }
}

/// Starts making and updating the copies. Call it once the app has its shared context.
public func ayuGramStartSessionBackup(sharedContext: SharedAccountContext) {
    AyuGramSessionMirror.shared.start(sharedContext: sharedContext)
}

// MARK: - The page

private let ayuSessionDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter
}()

private func ayuSessionBackupPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let accountManager = e.context.sharedContext.accountManager
    let backups = getBackedSessions()
    let live = ayuLivePeerIds(accountManager._internalAccountRecordsSync())
    let presentationData = e.presentationData

    func toast(_ text: String) {
        e.present(okUndoController(text, presentationData))
    }

    var sections: [AyuSettingsSection] = [
        AyuSettingsSection(footer: e.s("SessionBackup.AutoFooter"), [
            .toggle("auto", .symbol("arrow.triangle.2.circlepath", .green), e.s("SessionBackup.Auto"), subtitle: e.s("SessionBackup.AutoSub"), value: AyuGramSessionBackupSettings.isAutomatic) { value in
                AyuGramSessionBackupSettings.isAutomatic = value
                e.refresh()
            }
        ])
    ]

    if backups.isEmpty {
        sections.append(AyuSettingsSection(e.s("SessionBackup.Saved"), [
            .placeholder("empty", symbol: "key.fill", spinning: false, e.s("SessionBackup.EmptyTitle"), subtitle: e.s("SessionBackup.EmptyHint"))
        ]))
    } else {
        sections.append(AyuSettingsSection(e.s("SessionBackup.Saved"), backups.map { backup in
            let isLive = live.contains(backup.peerIdInternal)
            let name = backup.name ?? "ID \(backup.userId)"
            let subtitle = "ID \(backup.userId) · " + i18n("SessionBackup.LastBackupAt", e.locale, ayuSessionDateFormatter.string(from: backup.date))
            return .link("session\(backup.peerIdInternal)", .symbol("person.crop.circle.fill", isLive ? .green : .gray), name, subtitle: subtitle, label: e.s(isLive ? "SessionBackup.InApp" : "SessionBackup.OnlyBackup")) {
                var options: [(title: String, selected: Bool, apply: () -> Void)] = []
                var symbols: [String] = []
                if !isLive {
                    options.append((title: e.s("SessionBackup.RestoreOne"), selected: false, apply: {
                        ayuRestoreSessions(accountManager: accountManager, onMain: true, completion: { restored in
                            toast(i18n("SessionBackup.RestoreOK", e.locale, "\(restored)"))
                            e.refresh()
                        })
                    }))
                    symbols.append("arrow.uturn.backward")
                }
                options.append((title: e.s("SessionBackup.DeleteOne"), selected: false, apply: {
                    try? KeychainBackupManager.shared.deleteSession(for: "\(backup.peerIdInternal)")
                    e.refresh()
                }))
                symbols.append("trash")
                e.choose(options: options, symbols: symbols)
            }
        }))
    }

    sections.append(AyuSettingsSection(footer: e.s("SessionBackup.Tip"), [
        .link("backupNow", .symbol("square.and.arrow.down.fill", .blue), e.s("SessionBackup.BackupNow"), subtitle: e.s("SessionBackup.BackupNowSub")) {
            let _ = (combineLatest(queue: .mainQueue(), accountManager.accountRecords() |> take(1), e.context.sharedContext.activeAccountsWithInfo |> take(1))).start(next: { view, infos in
                var written: [Int64: Data] = [:]
                ayuBackupSessions(view, accountsWithInfo: infos.accounts, written: &written, names: [:], force: true)
                toast(e.s("SessionBackup.Done"))
                e.refresh()
            })
        },
        .link("restore", .symbol("arrow.uturn.backward.circle.fill", .indigo), e.s("SessionBackup.Restore"), subtitle: e.s("SessionBackup.RestoreSub")) {
            ayuRestoreSessions(accountManager: accountManager, onMain: true, completion: { restored in
                toast(restored == 0 ? e.s("SessionBackup.NothingToRestore") : i18n("SessionBackup.RestoreOK", e.locale, "\(restored)"))
                e.refresh()
            })
        },
        .link("deleteAll", .symbol("trash.fill", .red), e.s("SessionBackup.DeleteAllCopies"), subtitle: e.s("SessionBackup.DeleteAllSub")) {
            e.present(textAlertController(context: e.context, title: e.s("SessionBackup.DeleteAll.Title"), text: e.s("SessionBackup.DeleteAllText"), actions: [
                TextAlertAction(type: .destructiveAction, title: presentationData.strings.Common_Delete, action: {
                    do {
                        try KeychainBackupManager.shared.deleteAllSessions()
                    } catch let error {
                        SGLogger.shared.log("SessionBackup", "Error deleting all sessions: \(error)")
                    }
                    AyuGramSessionBackupSettings.isAutomatic = false
                    e.refresh()
                }),
                TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_Cancel, action: {})
            ]))
        }
    ]))
    return AyuSettingsPage(sections: sections)
}

public func sgSessionBackupManagerController(context: AccountContext, presentationData: PresentationData? = nil) -> ViewController {
    let strings = presentationData?.strings ?? context.sharedContext.currentPresentationData.with { $0 }.strings
    return ayuSettingsController(context: context, title: i18n("SessionBackup.Title", strings.baseLanguageCode), ayuSessionBackupPage)
}

func okUndoController(_ text: String, _ presentationData: PresentationData) -> UndoOverlayController {
    return UndoOverlayController(presentationData: presentationData, content: .succeed(text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false })
}
