//
//  MukaLiveContainer.swift
//  mukaIPA
//
//  LiveContainer (github.com/LiveContainer/LiveContainer, AGPL-3.0) runs any number of IPAs
//  inside one signed app, so the free Apple ID limit (3 apps / 10 App IDs) stops mattering.
//  mukaIPA installs and updates it from its official GitHub releases (never bundled here),
//  hands it the signing certificate and sends IPAs into it.
//  Needs proper testing on device.
//

import UIKit
import CoreData

@MainActor
enum MukaLiveContainer
{
    static let bundleIDPrefix = "com.kdt.livecontainer"
    static let downloadURL = URL(string: "https://github.com/LiveContainer/LiveContainer/releases/latest/download/LiveContainer.ipa")!
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/LiveContainer/LiveContainer/releases/latest")!
    private static let schemeURL = URL(string: "livecontainer://")!

    private static let sentCertificateKey = "mukaIPA.liveContainerCertificateSerial"

    /// Keeps the "Open in" menu alive while it is on screen.
    private static var documentController: UIDocumentInteractionController?

    // MARK: State

    static var isInstalled: Bool {
        UIApplication.shared.canOpenURL(self.schemeURL) || self.installedApp(in: DatabaseManager.shared.viewContext) != nil
    }

    static func installedApp(in context: NSManagedObjectContext) -> InstalledApp?
    {
        guard DatabaseManager.shared.isStarted else { return nil }
        let request = InstalledApp.fetchRequest() as NSFetchRequest<InstalledApp>
        request.predicate = NSPredicate(format: "%K BEGINSWITH %@", #keyPath(InstalledApp.bundleIdentifier), self.bundleIDPrefix)
        request.fetchLimit = 1
        return (try? context.fetch(request))?.first
    }

    static var installedVersion: String? {
        self.installedApp(in: DatabaseManager.shared.viewContext)?.version
    }

    /// Latest stable version tag on GitHub, e.g. "3.8.0".
    static func latestVersion() async -> String?
    {
        var request = URLRequest(url: self.latestReleaseAPI)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String
        else { return nil }
        return tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    }

    nonisolated static func isNewer(_ latest: String, than installed: String) -> Bool
    {
        latest.compare(installed, options: .numeric) == .orderedDescending
    }

    // MARK: Certificate

    /// True when LiveContainer doesn't have mukaIPA's current signing certificate yet.
    static var needsCertificate: Bool {
        guard let serial = CertificateManager.shared.activeCertificate?.serialNumber else { return false }
        return UserDefaults.standard.string(forKey: self.sentCertificateKey) != serial
    }

    /// Opens LiveContainer with mukaIPA's certificate (same callback LiveContainer uses for SideStore).
    @discardableResult
    static func sendCertificate() -> Bool
    {
        guard let certificate = CertificateManager.shared.activeCertificate else { return false }

        // Strict encoding: base64 "+" and "/" must survive the round trip.
        let allowed = CharacterSet.alphanumerics
        let cert = certificate.p12Data.base64EncodedString().addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let password = (certificate.password ?? "").addingPercentEncoding(withAllowedCharacters: allowed) ?? ""

        guard let url = URL(string: "livecontainer://certificate?cert=\(cert)&password=\(password)") else { return false }

        UserDefaults.standard.set(certificate.serialNumber, forKey: self.sentCertificateKey)
        UIApplication.shared.open(url)
        return true
    }

    // MARK: Install into LiveContainer

    /// Sends an IPA to LiveContainer: remote links go straight in, local files through the "Open in" menu.
    static func send(ipaURL: URL, from presentingViewController: UIViewController)
    {
        if self.needsCertificate
        {
            let alert = UIAlertController(
                title: "Сначала сертификат",
                message: "LiveContainer подписывает приложения сертификатом mukaIPA. Нажмите «Передать», LiveContainer откроется и сохранит его. Потом вернитесь в mukaIPA и повторите установку.",
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Передать", style: .default) { _ in self.sendCertificate() })
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            presentingViewController.present(alert, animated: true)
            return
        }

        if !ipaURL.isFileURL
        {
            var components = URLComponents()
            components.scheme = "livecontainer"
            components.host = "install"
            components.queryItems = [URLQueryItem(name: "url", value: ipaURL.absoluteString)]
            if let url = components.url { UIApplication.shared.open(url) }
            return
        }

        let controller = UIDocumentInteractionController(url: ipaURL)
        self.documentController = controller
        let view = presentingViewController.view!
        let shown = controller.presentOpenInMenu(from: CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1), in: view, animated: true)
        if !shown
        {
            let alert = UIAlertController(title: "Не получилось", message: "Не найден LiveContainer. Установите его на главной mukaIPA.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            presentingViewController.present(alert, animated: true)
        }
    }

    /// Not the LiveContainer IPA itself (that one is always installed as a normal app).
    static func canSend(_ ipaURL: URL) -> Bool
    {
        guard self.isInstalled else { return false }
        return !ipaURL.absoluteString.contains("LiveContainer/LiveContainer/releases")
    }
}
