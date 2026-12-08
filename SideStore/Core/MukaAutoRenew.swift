//
//  MukaAutoRenew.swift
//  mukaIPA
//
//  If the owner forgets to refresh, mukaIPA renews everything by itself
//  as soon as it gets a chance (app opened / brought to foreground) and
//  any active app (mukaIPA included) has less than a day left.
//  Needs proper testing on device with LocalDevVPN on and off.
//

import UIKit
import CoreData

@MainActor
enum MukaAutoRenew
{
    /// Renew when less than this is left before an app's signature expires.
    static let threshold: TimeInterval = 24 * 60 * 60

    /// Don't retry more often than this (a failed attempt without VPN shouldn't loop).
    private static let retryInterval: TimeInterval = 30 * 60
    private static let lastAttemptKey = "mukaIPA.autoRenewLastAttempt"

    private static var isRunning = false
    private static var observer: NSObjectProtocol?

    static func start()
    {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                // Give the boot sequence and LocalDevVPN a moment first.
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                await MukaAutoRenew.renewIfNeeded()
            }
        }
    }

    static func renewIfNeeded() async
    {
        guard !isRunning,
              UIApplication.shared.applicationState == .active,
              UserDefaults.standard.isBackgroundRefreshEnabled,
              UserDefaults.standard.hasCompletedOnboarding,
              Keychain.shared.appleIDEmailAddress != nil
        else { return }

        let lastAttempt = UserDefaults.standard.object(forKey: lastAttemptKey) as? Date ?? .distantPast
        guard Date().timeIntervalSince(lastAttempt) > retryInterval else { return }

        do { try await DatabaseManager.shared.start() }
        catch { return }

        let context = DatabaseManager.shared.persistentContainer.newBackgroundContext()
        let deadline = Date().addingTimeInterval(threshold)
        let apps: [InstalledApp] = await context.perform {
            let all = InstalledApp.fetchAppsForRefreshingAll(in: context)
            // Only bother if something is about to expire; then renew everything at once
            // (mukaIPA stays last in the list because reinstalling itself closes the app).
            guard all.contains(where: { $0.expirationDate < deadline }) else { return [] }
            return all.filter { $0.bundleIdentifier != StoreApp.altstoreAppID || $0.expirationDate < deadline }
        }
        guard !apps.isEmpty else { return }

        isRunning = true
        UserDefaults.standard.set(Date(), forKey: lastAttemptKey)
        debugLog("[MukaAutoRenew] Auto-renewing \(apps.count) app(s) expiring within 24h")

        do {
            _ = try AppManager.shared.backgroundRefresh(apps, presentsNotifications: true) { _ in
                Task { @MainActor in
                    MukaAutoRenew.isRunning = false
                    NotificationCenter.default.post(name: .mukaHomeNeedsRefresh, object: nil)
                }
            }
        } catch {
            isRunning = false
            debugLog("[MukaAutoRenew] Failed to start auto-renew: \(error)")
        }
    }
}
