//
//  OperationError.swift
//  SideStore
//
//  Created by Magesh K on 3/9/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import Foundation

public enum OperationError: LocalizedError, CustomNSError, Sendable, Equatable {
    case noInstalledApps
    case noSources
    case notAuthenticated
    case timedOut
    case unableToConnectSideJIT
    case unableToRespondSideJITDevice
    case unknownResult

    case cacheClearError(errors: [String])
    case certificateExpired(appName: String)
    case certificateRevoked(appName: String)
    case customCertificateExpired(appName: String, activeTeam: String)
    case customCertificateRevoked(appName: String, activeTeam: String)
    case forbidden(failureReason: String, file: String = #fileID, line: UInt = #line)
    case invalidApp(reason: String)
    case invalidPairingFile(reason: String)
    case invalidParameters(String)
    case invalidResponse(reason: String)
    case invalidVPN(reason: String)
    case minimuxerNotStarted(reason: String)
    case missingAppBundle(reason: String)
    case missingAppGroup(name: String)
    case missingInfoPlist(reason: String)
    case missingProvisioningProfile(reason: String)
    case missingUpdate(appName: String)
    case noConnection(reason: String)
    case noDevice(reason: String)
    case noVPN(reason: String)
    case notReachable(reason: String)
    case openAppFailed(name: String)
    case pairingNotComplete(reason: String)
    case pledgeInactive(appName: String)
    case SideJITIssue(error: String)
    case unknownUDID(reason: String)

    public static var cancelled: CancellationError { CancellationError() }

    public var rawDescription: String {
        switch self {
        case .noInstalledApps:
            return "Нет активных приложений, которые нужно продлить."
        case .noSources:
            return "There are no SideStore sources."
        case .notAuthenticated:
            return "Вы не вошли в Apple ID. Войдите на вкладке «Главная» → «Apple ID»."
        case .timedOut:
            return "Операция заняла слишком много времени. Проверьте интернет и LocalDevVPN и попробуйте ещё раз."
        case .unableToConnectSideJIT:
            return "Unable to connect to SideJITServer. Please check that you are on the same Wi-Fi of and your Firewall has been set correctly on your server."
        case .unableToRespondSideJITDevice:
            return "SideJITServer is unable to connect to your iDevice. Please make sure you have paired your iDevice by running 'SideJITServer -y', or try refreshing SideJITServer from Settings."
        case .unknownResult:
            return "The operation returned an unknown result."

        case .cacheClearError(let errors):
            return "An error occurred while clearing the cache: \(errors.joined(separator: "\n"))"
        case .certificateExpired(let appName):
            return "Сертификат, которым подписано «\(appName)», истёк. Продлите или переустановите приложение."
        case .certificateRevoked(let appName):
            return "Сертификат, которым подписано «\(appName)», отозван Apple. Продлите или переустановите приложение."
        case .customCertificateExpired(_, let activeTeam):
            return "Your active custom/third-party signing certificate (Team: \(activeTeam)) has expired.\n\nIf you did not intend to use a custom certificate, please reset it in Settings -> Advanced -> Certificates."
        case .customCertificateRevoked(_, let activeTeam):
            return "Your active custom/third-party signing certificate (Team: \(activeTeam)) was revoked on the Developer Portal.\n\nIf you did not intend to use a custom certificate, please reset it in Settings -> Advanced -> Certificates."
        case .forbidden(let reason, _, _):
            return reason
        case .invalidApp(let reason):
            return "Файл приложения повреждён или это не IPA: \(reason)"
        case .invalidPairingFile(let reason):
            return "Файл сопряжения не подходит: \(reason)\n\nСоздайте новый файл сопряжения на компьютере (iloader) и добавьте его в mukaIPA: «Главная» → «Файл сопряжения»."
        case .invalidParameters(let msg):
            return "Invalid parameters: \n\(msg)"
        case .invalidResponse(let reason):
            return "Сервер ответил с ошибкой: \(reason)"
        case .invalidVPN(let reason):
            return "Ошибка VPN:\n\(reason)\n\nОткройте LocalDevVPN, включите его и вернитесь в mukaIPA."
        case .minimuxerNotStarted(let reason):
            return "Подключение к iPhone ещё не готово: \(reason)\n\nДобавьте файл сопряжения («Главная» → «Файл сопряжения») и включите LocalDevVPN."
        case .missingAppBundle(let reason):
            return "The app bundle could not be found: \(reason)"
        case .missingAppGroup(let name):
            return "Нет доступа к общей папке приложения «\(name)». Переустановите mukaIPA."
        case .missingInfoPlist(let reason):
            return "The app's Info.plist could not be found: \(reason)"
        case .missingProvisioningProfile(let reason):
            return "A provisioning profile for the app could not be found: \(reason)"
        case .missingUpdate(let appName):
            return "No supported update could be found for “\(appName)”."
        case .noConnection(let reason):
            return "Нет подключения к сети:\n\(reason)\n\nПодключитесь к Wi‑Fi и попробуйте ещё раз."
        case .noDevice(let reason):
            return "mukaIPA не может подключиться к iPhone:\n\(reason)\n\nВключите LocalDevVPN и проверьте, что файл сопряжения добавлен («Главная» → «Файл сопряжения»)."
        case .noVPN(let reason):
            return "Ошибка VPN:\n\(reason)\n\nОткройте LocalDevVPN, включите его и вернитесь в mukaIPA."
        case .notReachable(let reason):
            return reason.isEmpty ? "iPhone недоступен. Включите LocalDevVPN и попробуйте ещё раз." : reason
        case .openAppFailed(let name):
            return "iOS не разрешила mukaIPA открыть «\(name)»."
        case .pairingNotComplete(let reason):
            return "Нужен файл сопряжения.\n\nБез него mukaIPA не может устанавливать приложения на iPhone. Создайте файл один раз на компьютере (программа iloader), отправьте его на iPhone и добавьте: «Главная» → «Файл сопряжения». Затем включите LocalDevVPN." + (reason.localizedCaseInsensitiveContains("No valid pairing file") ? "" : "\n\nПодробности: \(reason)")
        case .pledgeInactive(let appName):
            return "Your pledge is no longer active. Please renew it to continue using \(appName) normally."
        case .SideJITIssue(let error):
            return "An error occurred while using SideJIT: \(error)"
        case .unknownUDID(let reason):
            return "mukaIPA не смог определить UDID этого iPhone: \(reason)\n\nСоздайте новый файл сопряжения через iloader и добавьте его: «Главная» → «Файл сопряжения»."
        }
    }

    public var errorDescription: String? {
        return self.failureReason
    }

    public var failureReason: String? {
        return NSLocalizedString(self.rawDescription, comment: "")
    }

    public var recoverySuggestion: String? {
        switch self {
        case .invalidPairingFile:
            return NSLocalizedString("Import a valid mobiledevicepairing file.", comment: "")
        case .invalidVPN, .noVPN:
            return NSLocalizedString("Make sure LocalDevVPN is connected and running!", comment: "")
        case .noConnection:
            return NSLocalizedString("Connect to a Wi-Fi network, Bridge or a Wired network connection!", comment: "")
        default:
            return nil
        }
    }
}
