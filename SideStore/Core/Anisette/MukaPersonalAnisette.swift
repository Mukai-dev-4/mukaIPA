//
//  MukaPersonalAnisette.swift
//  mukaIPA
//
//  A personal Anisette identity, provisioned through a Mac-based server.
//

import Foundation
import AnisetteKit
import SideSign

/// mukaIPA: Apple answers sign-ins made with a server's shared identity (`GET /` on the Anisette server)
/// with -36607 "Unable to sign you in… Try again later", because a great many people sign in through it.
/// SideStore instead provisions its own identity (adi.pb) through the server's V3 protocol, and that is
/// what this does. Checked against mac-ani.jkcoxson.com on 2026-12-08: provisioning succeeds and Apple
/// accepts the identity at sign-in.
///
/// An adi.pb is read back by the server that provisioned it, so that server is remembered. When it can't
/// be used any more, a new identity is provisioned on the next Mac-based server.
enum MukaPersonalAnisette {
    private static let blobServerKey = "mukaIPA.anisetteBlobServer"
    private static let routingInfoKey = "mukaIPA.anisetteRoutingInfo"

    /// The server that provisioned the stored adi.pb.
    static var blobServerURL: String? {
        get { UserDefaults.standard.string(forKey: blobServerKey) }
        set { UserDefaults.standard.set(newValue, forKey: blobServerKey) }
    }

    private static var routingInfo: String? {
        get { UserDefaults.standard.string(forKey: routingInfoKey) }
        set { UserDefaults.standard.set(newValue, forKey: routingInfoKey) }
    }

    /// Forgets the personal identity, so the next request provisions a new one.
    static func reset() {
        AnisetteConfigManager.shared.anisetteAdiBlob = nil
        blobServerURL = nil
        routingInfo = nil
        debugLog("[MukaPersonalAnisette] Personal Anisette identity reset.")
    }

    /// Remembers an adi.pb that was provisioned on `server` by another code path.
    static func remember(adiPb: Data, server: String) {
        AnisetteConfigManager.shared.anisetteAdiBlob = adiPb.base64EncodedString()
        blobServerURL = server
    }

    static func fetch() async throws -> ALTAnisetteData {
        let identifier = await AnisetteConfigManager.shared.resolveDeviceIdentifier()
        let headers = await AnisetteConfigManager.shared.makeRequestHeaders()
        var lastError: Error = SideSign.AnisetteError.noServersConfigured

        // 1. The identity we already have, on the server that provisioned it.
        if let blobString = AnisetteConfigManager.shared.anisetteAdiBlob,
           let adiPb = Data(base64Encoded: blobString), !adiPb.isEmpty,
           let serverString = blobServerURL, let server = URL(string: serverString)
        {
            do {
                let anisetteData = try await self.freshHeaders(from: server, identifier: identifier, adiPb: adiPb, overrides: headers)
                UserDefaults.standard.menuAnisetteURL = server.absoluteString
                return anisetteData
            } catch {
                lastError = error
                debugLog("[MukaPersonalAnisette] Stored identity on \(server.absoluteString) failed: \(error)")
            }
        }

        // 2. A new identity, starting with the server that worked last.
        var servers = AppConstants.Anisette.Servers.macServerURLs.compactMap { URL(string: $0) }
        let preferredServer = blobServerURL ?? UserDefaults.standard.menuAnisetteURL
        if let index = servers.firstIndex(where: { $0.absoluteString == preferredServer }) {
            let server = servers.remove(at: index)
            servers.insert(server, at: 0)
        }

        for server in servers {
            do {
                debugLog("[MukaPersonalAnisette] Provisioning a personal identity on \(server.absoluteString)...")
                let (anisetteData, newAdiBlob) = try await SideSign.AnisetteDataManager.shared.fetchAnisetteData(
                    mode: .remote(server: server),
                    identifier: identifier,
                    existingAdiBlob: nil,
                    headers: headers
                )
                if let newAdiBlob, !newAdiBlob.isEmpty {
                    self.remember(adiPb: newAdiBlob, server: server.absoluteString)
                    self.routingInfo = anisetteData.routingInfo
                }
                UserDefaults.standard.menuAnisetteURL = server.absoluteString
                debugLog("[MukaPersonalAnisette] Personal identity ready on \(server.absoluteString).")
                return anisetteData
            } catch {
                lastError = error
                debugLog("[MukaPersonalAnisette] Provisioning on \(server.absoluteString) failed: \(error)")
            }
        }

        throw lastError
    }

    /// Asks `server` for fresh one-time headers for an identity it provisioned (V3 `/v3/get_headers`).
    /// Unlike SideSign, this never falls back to the server's shared identity.
    private static func freshHeaders(from server: URL, identifier: UUID, adiPb: Data, overrides: AnisetteRequestHeaders) async throws -> ALTAnisetteData {
        let baseURL = server.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(baseURL)/v3/get_headers") else {
            throw SideSign.AnisetteError.invalidAnisetteData
        }

        let identifierHex = withUnsafeBytes(of: identifier.uuid) { Array($0) }
            .map { String(format: "%02x", $0) }
            .joined()

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = AppConstants.Anisette.remoteRequestTimeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "identifier": identifierHex,
            "adi_pb": adiPb.base64EncodedString(),
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oneTimePassword = json[AnisetteConstants.Headers.oneTimePassword] as? String, !oneTimePassword.isEmpty,
              let machineID = json[AnisetteConstants.Headers.machineID] as? String, !machineID.isEmpty
        else {
            throw SideSign.AnisetteError.invalidAnisetteData
        }

        let savedRoutingInfo = self.routingInfo
        let requestHeaders = AnisetteRequestHeaders.defaultHeaders
            .applyingOverrides(overrides)
            .with {
                $0.oneTimePassword = oneTimePassword
                $0.machineID = machineID
                if $0.deviceID == nil { $0.deviceID = identifier.uuidString.uppercased() }
                if overrides.routingInfo == nil, let savedRoutingInfo, !savedRoutingInfo.isEmpty {
                    $0.routingInfo = savedRoutingInfo
                }
                $0.clientTime = nil
                $0.date = Date()
            }

        let dictionary = AnisetteHeadersDTO.toDictionary(from: requestHeaders)
        return try SideSign.AnisetteDataManager.validateAndCreateAnisetteData(from: dictionary)
    }
}
