//
//  MukaAppIDReserve.swift
//  mukaIPA
//
//  A free Apple ID can hold 10 App IDs, each one frees up 7 days after it was registered.
//  mukaIPA's own App IDs expire too and are re-registered when mukaIPA renews itself,
//  so installs of other apps must always leave room for them.
//

import Foundation
import SideSign

struct MukaAppIDReserveError: LocalizedError
{
    let message: String

    var errorDescription: String? { self.message }
    var failureReason: String? { self.message }
}

enum MukaAppIDReserve
{
    /// mukaIPA's own (resigned) bundle ID, e.g. com.SideStore.SideStore.ABCDE12345.
    static var ownBundleID: String {
        (Bundle.main.bundleIdentifier ?? "com.SideStore.SideStore").lowercased()
    }

    /// App IDs mukaIPA itself needs: the app plus each extension (widget).
    static var reservedCount: Int {
        guard let plugInsURL = Bundle.main.builtInPlugInsURL,
              let items = try? FileManager.default.contentsOfDirectory(atPath: plugInsURL.path)
        else { return 1 }
        return 1 + items.filter { $0.hasSuffix(".appex") }.count
    }

    /// Returns an error if registering `requiredAppIDs` new App IDs would leave no room for mukaIPA.
    static func check(bundleIdentifier: String,
                      appName: String,
                      requiredAppIDs: Int,
                      existingAppIDs: [ALTAppID],
                      nextFreeDate: Date?) -> MukaAppIDReserveError?
    {
        let own = self.ownBundleID
        // mukaIPA (and its widget) may always use the reserved App IDs.
        guard !bundleIdentifier.lowercased().hasPrefix(own) else { return nil }

        let otherCount = existingAppIDs.filter { !$0.bundleIdentifier.lowercased().hasPrefix(own) }.count
        let allowedForOthers = Team.maximumFreeAppIDs - self.reservedCount
        guard otherCount + requiredAppIDs > allowedForOthers else { return nil }

        let left = max(0, allowedForOthers - otherCount)
        var message = "Не хватает App ID для «\(appName)»: нужно \(requiredAppIDs), свободно \(left). "
        message += "\(self.reservedCount) App ID оставлены для продления самой mukaIPA, чтобы она не перестала открываться."
        if let nextFreeDate
        {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ru_RU")
            formatter.dateFormat = "d MMMM, HH:mm"
            message += " Следующий App ID освободится \(formatter.string(from: nextFreeDate))."
        }
        message += " Или установите приложение в LiveContainer — там App ID не нужны."
        return MukaAppIDReserveError(message: message)
    }
}
