//
//  AnisetteProvider.swift
//  SideStore
//
//  Created by Magesh K on 8/9/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation
import SideSign

enum AnisetteProvider {
    static func fetch(handler: AnisetteServerHandler? = nil) async throws -> ALTAnisetteData {
        // mukaIPA: every result goes through MukaAnisetteFix, so Apple never gets a client info it rejects.
        let anisetteData = try await self.fetchAnisetteData(handler: handler)
        return MukaAnisetteFix.sanitized(anisetteData)
    }

    private static func fetchAnisetteData(handler: AnisetteServerHandler?) async throws -> ALTAnisetteData {
        if UserDefaults.standard.useOnDeviceAnisette {
            debugLog("[AnisetteProvider] Fetching anisette via On-Device Anisette (ODA)...")
            do {
                return try await OnDeviceAnisetteManager.shared.fetchAnisetteData()
            } catch {
                // mukaIPA: if on-device Anisette can't be set up (network, storage), try the Anisette servers
                // before failing the sign-in. The original error is kept if they fail too. Needs proper testing.
                debugLog("[AnisetteProvider] ODA failed (\(error)), trying remote Anisette servers...")
                if let anisetteData = try? await fetchRemote(handler: handler) {
                    return anisetteData
                }
                throw error
            }
        } else {
            debugLog("[AnisetteProvider] Fetching anisette via remote server...")
            return try await fetchRemote(handler: handler)
        }
    }

    private static func fetchRemote(handler: AnisetteServerHandler? = nil) async throws -> ALTAnisetteData {
        // mukaIPA: a personal identity provisioned through a Mac-based server comes first, like in SideStore.
        // The servers' shared identity makes Apple answer -36607 "Try again later", so it is only a fallback.
        do {
            return try await MukaPersonalAnisette.fetch()
        } catch {
            debugLog("[AnisetteProvider] Personal Anisette identity failed (\(error)), trying the shared one...")
        }

        // Fallback: Mac-based servers read directly. They hand out complete, already provisioned headers.
        let macServerError: Error
        do {
            return try await MukaAnisetteFix.fetchFromMacServers()
        } catch {
            macServerError = error
            debugLog("[AnisetteProvider] Mac-based Anisette servers failed (\(error)), trying the server list...")
        }

        let serverUrlStrings = await AnisetteServersManager.shared.getActiveServerURLs()
        let servers = serverUrlStrings.compactMap { URL(string: $0) }.filter { !MukaAnisetteFix.isMacServer($0) }
        guard !servers.isEmpty else {
            throw macServerError
        }

        let lastServer = UserDefaults.standard.menuAnisetteURL
        let startIndex = servers.firstIndex(where: { $0.absoluteString == lastServer }) ?? 0

        let provider = SideSign.AnisetteDataManager.shared
        // mukaIPA: an adi.pb provisioned on a Mac-based server is not handed to the other servers.
        let blobIsFromMacServer = MukaPersonalAnisette.blobServerURL
            .flatMap { URL(string: $0) }
            .map { MukaAnisetteFix.isMacServer($0) } ?? false
        let existingBlob = blobIsFromMacServer ? nil : AnisetteConfigManager.shared.anisetteAdiBlob.flatMap { Data(base64Encoded: $0) }
        let identifier = await AnisetteConfigManager.shared.resolveDeviceIdentifier()
        let headers = await AnisetteConfigManager.shared.makeRequestHeaders()

        let (anisetteData, newAdiBlob) = try await provider.fetchAnisetteDataWithFailover(
            servers: UserDefaults.standard.disableAnisetteRotation ? [servers[startIndex]] : servers,
            startIndex: startIndex,
            identifier: identifier,
            existingAdiBlob: existingBlob,
            headers: headers,
            onError: { error in
                if let anisetteError = error as? SideSign.AnisetteError,
                   case .outdatedV1Server(let serverURL, _) = anisetteError {
                    if UserDefaults.standard.defaultServerURL == serverURL.absoluteString {
                        return true
                    }
                    if let handler = handler {
                        let shouldContinue = try await handler.warnOutdatedAnisetteServer()
                        if shouldContinue {
                            UserDefaults.standard.defaultServerURL = serverURL.absoluteString
                        }
                        return shouldContinue
                    }
                }
                return false
            },
            onSuccess: { successfulServer in
                UserDefaults.standard.menuAnisetteURL = successfulServer.absoluteString
                debugLog("[AnisetteProvider] Successfully fetched Anisette data from \(successfulServer.absoluteString)")
            }
        )

        if let freshBlob = newAdiBlob {
            // mukaIPA: remember which server made it, so the personal identity path reads it back there.
            MukaPersonalAnisette.remember(adiPb: freshBlob, server: UserDefaults.standard.menuAnisetteURL)
        }

        return anisetteData
    }
}

/// mukaIPA: workarounds for Apple's sign-in changes in November 2026 (SideStore issue #1745):
/// - since 2026-11-20 Apple's GSA edge answers HTTP 503 when X-Mme-Client-Info contains "macOS;",
/// - old "Mac OS X;10.x" identities are rejected with -22410 / -23782,
/// - new on-device (Android-ADI) identities are refused, so Mac-based Anisette servers are used first.
/// Needs proper testing.
enum MukaAnisetteFix {
    static func isMacServer(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return AppConstants.Anisette.Servers.macServerURLs.contains { URL(string: $0)?.host?.lowercased() == host }
    }

    /// Fixes an X-Mme-Client-Info value so Apple's servers accept it.
    static func sanitizedClientInfo(_ clientInfo: String?) -> String {
        guard var info = clientInfo?.trimmingCharacters(in: .whitespacesAndNewlines), !info.isEmpty else {
            return AppConstants.Anisette.defaultClientInfo
        }

        info = info.replacingOccurrences(of: "macOS;", with: "Mac OS X;")
        if let range = info.range(of: "<Mac OS X;10\\.[0-9.]+;[A-Za-z0-9]+>", options: .regularExpression) {
            info.replaceSubrange(range, with: "<Mac OS X;26.6;25F84>")
        }
        return info
    }

    static func sanitized(_ anisetteData: ALTAnisetteData) -> ALTAnisetteData {
        var anisetteData = anisetteData
        anisetteData.clientInfo = self.sanitizedClientInfo(anisetteData.clientInfo)
        return anisetteData
    }

    /// Tries the Mac-based servers (the last successful one first) and returns the first valid Anisette data.
    static func fetchFromMacServers() async throws -> ALTAnisetteData {
        var serverURLs = AppConstants.Anisette.Servers.macServerURLs.compactMap { URL(string: $0) }
        if let lastIndex = serverURLs.firstIndex(where: { $0.absoluteString == UserDefaults.standard.menuAnisetteURL }) {
            let lastServerURL = serverURLs.remove(at: lastIndex)
            serverURLs.insert(lastServerURL, at: 0)
        }

        var lastError: Error = SideSign.AnisetteError.noServersConfigured
        for serverURL in serverURLs {
            do {
                let anisetteData = try await self.fetchFromMacServer(serverURL)
                UserDefaults.standard.menuAnisetteURL = serverURL.absoluteString
                debugLog("[MukaAnisetteFix] Got Anisette data from \(serverURL.absoluteString)")
                return anisetteData
            } catch {
                lastError = error
                debugLog("[MukaAnisetteFix] \(serverURL.absoluteString) failed: \(error)")
            }
        }
        throw lastError
    }

    /// Reads the complete headers a Mac-based (V1) server returns on `GET /`. The server's own identity
    /// (Device-Id, LU, RINFO, serial) is kept as-is so it matches its machine ID and one-time password.
    static func fetchFromMacServer(_ serverURL: URL) async throws -> ALTAnisetteData {
        var request = URLRequest(url: serverURL)
        request.httpMethod = "GET"
        request.timeoutInterval = AppConstants.Anisette.remoteRequestTimeout
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: String]
        else {
            throw SideSign.AnisetteError.invalidAnisetteData
        }

        typealias Keys = AppConstants.Anisette.Headers
        let serverKeys = [Keys.machineID, Keys.oneTimePassword, Keys.localUserID, Keys.routingInfo,
                          Keys.deviceID, Keys.serialNumber, Keys.clientTime, Keys.locale, Keys.timeZone]

        var headers: [String: String] = [:]
        for key in serverKeys {
            if let value = json.first(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame })?.value, !value.isEmpty {
                headers[key] = value
            }
        }

        headers[Keys.clientInfo] = AppConstants.Anisette.defaultClientInfo
        headers[Keys.userAgent] = AppConstants.Anisette.defaultUserAgent
        if headers[Keys.serialNumber] == nil { headers[Keys.serialNumber] = "0" }
        if headers[Keys.clientTime] == nil { headers[Keys.clientTime] = ISO8601DateFormatter().string(from: Date()) }
        if headers[Keys.locale] == nil { headers[Keys.locale] = "en_US" }
        if headers[Keys.timeZone] == nil { headers[Keys.timeZone] = "UTC" }

        return try SideSign.AnisetteDataManager.validateAndCreateAnisetteData(from: headers)
    }
}
