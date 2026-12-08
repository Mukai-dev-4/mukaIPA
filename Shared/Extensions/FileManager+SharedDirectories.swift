//
//  FileManager+SharedDirectories.swift
//  AltStore
//
//  Created by Riley Testut on 5/14/20.
//  Copyright © 2020 Riley Testut. All rights reserved.
//

import Foundation

public extension FileManager
{
    var altstoreSharedDirectory: URL? {
        #if os(tvOS)
        return self.cachesDirectory
        #else
        // mukaIPA: tools like Sideloadly may rename or drop the App Group when re-signing,
        // so use any App Group the app was signed with.
        if let appGroup = Bundle.main.altstoreAppGroup ?? Bundle.main.appGroups.first,
           let sharedDirectoryURL = self.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
        {
            return sharedDirectoryURL
        }

        // mukaIPA: no App Group at all — keep the data in the app's own sandbox instead of refusing to start
        // (only in the main app; the widget then simply shows no data). Needs proper testing on device.
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        let fallbackURL = self.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("mukaIPA-Shared", isDirectory: true)
        try? self.createDirectory(at: fallbackURL, withIntermediateDirectories: true, attributes: nil)
        return fallbackURL
        #endif
    }
    
    var appBackupsDirectory: URL? {
        let appBackupsDirectory = self.altstoreSharedDirectory?.appendingPathComponent("Backups", isDirectory: true)
        return appBackupsDirectory
    }
    
    func backupDirectoryURL(forBundleIdentifier bundleIdentifier: String) -> URL?
    {
        let backupDirectoryURL = self.appBackupsDirectory?.appendingPathComponent(bundleIdentifier, isDirectory: true)
        return backupDirectoryURL
    }
    
    func deleteBackup(forBundleIdentifier bundleIdentifier: String) throws
    {
        debugLog("[FileManager] deleteBackup() started for \(bundleIdentifier)")
        defer { debugLog("[FileManager] deleteBackup() completed for \(bundleIdentifier)") }
        
        guard let backupDirectoryURL = self.backupDirectoryURL(forBundleIdentifier: bundleIdentifier) else {
            debugLog("[FileManager] deleteBackup: Failed to construct backup directory URL for \(bundleIdentifier)")
            return
        }
        
        guard self.fileExists(atPath: backupDirectoryURL.path) else {
            debugLog("[FileManager] deleteBackup: No backup directory exists at \(backupDirectoryURL.path)")
            return
        }
        
        try self.removeItem(at: backupDirectoryURL)
        debugLog("[FileManager] Successfully deleted backup directory for \(bundleIdentifier) at \(backupDirectoryURL.path)")
    }
}
