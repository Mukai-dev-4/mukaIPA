//
//  HomeView.swift
//  mukaIPA
//
//  "Главная" tab: setup status (pairing file, LocalDevVPN, Apple ID) with one-tap fixes,
//  quick actions, signature expiry of installed apps, free Apple ID limits, news, tips and Telegram.
//

import SwiftUI
import CoreData
import SideSign

extension Notification.Name
{
    /// Posted after setup changes (pairing file, sign-in) so the Home tab refreshes right away.
    static let mukaHomeNeedsRefresh = Notification.Name("mukaHomeNeedsRefresh")
}

/// What the Home buttons do. Provided by `TabBarController`.
struct HomeActions
{
    var installIPA: () -> Void = {}
    var refreshAll: () -> Void = {}
    var openMyApps: () -> Void = {}
    var openSetup: () -> Void = {}
    var addPairingFile: () -> Void = {}
    var signIn: () -> Void = {}
    var installLiveContainer: () -> Void = {}
}

// MARK: - Model

struct HomeAppInfo: Identifiable, Equatable
{
    let id: String
    let name: String
    let version: String
    let refreshedDate: Date
    let expirationDate: Date
    let isMukaIPA: Bool
}

struct HomeNewsInfo: Identifiable, Equatable
{
    let id: String
    let title: String
    let caption: String
    let date: Date
    let url: URL?
}

final class HomeModel: ObservableObject
{
    @Published private(set) var hasPairingFile = false
    @Published private(set) var isVPNConnected = false
    @Published private(set) var isVPNInstalled = false
    @Published private(set) var isAuthenticated = false
    @Published private(set) var appleID: String?
    @Published private(set) var isFreeAccount = true
    @Published private(set) var apps: [HomeAppInfo] = []
    @Published private(set) var icons: [String: UIImage] = [:]
    @Published private(set) var recentAppIDCount: Int?
    @Published private(set) var news: [HomeNewsInfo] = []
    @Published private(set) var now = Date()
    @Published private(set) var isLiveContainerInstalled = false
    @Published private(set) var liveContainerVersion: String?
    @Published private(set) var liveContainerLatest: String?
    @Published private(set) var liveContainerNeedsCertificate = false
    private var isFetchingLiveContainerLatest = false

    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var isCheckingVPN = false
    private var isReloadScheduled = false
    private var loadingIcons: Set<String> = []

    var readyCount: Int {
        [self.hasPairingFile, self.isVPNConnected, self.isAuthenticated].filter { $0 }.count
    }

    init()
    {
        let center = NotificationCenter.default
        for name in [UIApplication.didBecomeActiveNotification, Notification.Name.mukaHomeNeedsRefresh]
        {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            }
            self.observers.append(observer)
        }

        let observer = center.addObserver(forName: .NSManagedObjectContextObjectsDidChange, object: nil, queue: .main) { [weak self] notification in
            guard DatabaseManager.shared.isStarted,
                  let context = notification.object as? NSManagedObjectContext,
                  context === DatabaseManager.shared.viewContext
            else { return }
            self?.scheduleReload()
        }
        self.observers.append(observer)
    }

    deinit
    {
        self.observers.forEach { NotificationCenter.default.removeObserver($0) }
        self.timer?.invalidate()
    }

    /// Called when Home appears: full refresh, then a light status check every few seconds.
    func start()
    {
        self.refresh()

        self.timer?.invalidate()
        self.timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.refreshLiveStatus()
        }
    }

    func stop()
    {
        self.timer?.invalidate()
        self.timer = nil
    }

    func refresh()
    {
        let isAuthenticated = AuthManager.shared.isAuthenticated
        if self.isAuthenticated != isAuthenticated { self.isAuthenticated = isAuthenticated }

        let appleID = AuthManager.shared.currentAppleID
        if self.appleID != appleID { self.appleID = appleID }

        self.refreshLiveStatus()
        self.reloadData()
        self.refreshLiveContainer()
    }

    private func refreshLiveContainer()
    {
        MainActor.assumeIsolated {
            let isInstalled = MukaLiveContainer.isInstalled
            if self.isLiveContainerInstalled != isInstalled { self.isLiveContainerInstalled = isInstalled }

            let version = MukaLiveContainer.installedVersion
            if self.liveContainerVersion != version { self.liveContainerVersion = version }

            let needsCertificate = isInstalled && MukaLiveContainer.needsCertificate
            if self.liveContainerNeedsCertificate != needsCertificate { self.liveContainerNeedsCertificate = needsCertificate }
        }

        guard self.liveContainerLatest == nil, !self.isFetchingLiveContainerLatest else { return }
        self.isFetchingLiveContainerLatest = true
        Task { @MainActor [weak self] in
            let latest = await MukaLiveContainer.latestVersion()
            guard let self = self else { return }
            self.isFetchingLiveContainerLatest = false
            self.liveContainerLatest = latest
        }
    }

    private func refreshLiveStatus()
    {
        self.now = Date()

        let hasPairingFile = PairingFileManager.shared.hasPairingFile()
        if self.hasPairingFile != hasPairingFile { self.hasPairingFile = hasPairingFile }

        let isVPNInstalled = MukaStatusCheck.isLocalDevVPNInstalled
        if self.isVPNInstalled != isVPNInstalled { self.isVPNInstalled = isVPNInstalled }

        self.checkVPN()
    }

    private func checkVPN()
    {
        guard !self.isCheckingVPN else { return }
        self.isCheckingVPN = true

        // ConnectionConfig is updated on the main thread, so read it here, not in the background task.
        let peerIp = MukaStatusCheck.tunnelPeerIp

        // The check can take up to ~200 ms, so keep it off the main thread.
        Task.detached(priority: .utility) { [weak self] in
            let isConnected = MukaStatusCheck.isVPNConnected(peerIp: peerIp)
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.isCheckingVPN = false
                if self.isVPNConnected != isConnected { self.isVPNConnected = isConnected }
            }
        }
    }

    private func scheduleReload()
    {
        guard !self.isReloadScheduled else { return }
        self.isReloadScheduled = true

        // Core Data posts many change notifications in a row; reload once they settle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self = self else { return }
            self.isReloadScheduled = false
            self.reloadData()
        }
    }

    func reloadData()
    {
        guard DatabaseManager.shared.isStarted else { return }
        let context = DatabaseManager.shared.viewContext

        // Installed (active) apps, soonest expiring first.
        let installedApps = InstalledApp.fetchActiveApps(in: context)
        let apps = installedApps.map { app in
            HomeAppInfo(
                id: app.bundleIdentifier,
                name: app.name,
                version: app.version,
                refreshedDate: app.refreshedDate,
                expirationDate: app.expirationDate,
                isMukaIPA: app.bundleIdentifier == StoreApp.altstoreAppID
            )
        }
        .sorted { $0.expirationDate < $1.expirationDate }
        if self.apps != apps { self.apps = apps }

        for app in installedApps where self.icons[app.bundleIdentifier] == nil && !self.loadingIcons.contains(app.bundleIdentifier)
        {
            let bundleID = app.bundleIdentifier
            self.loadingIcons.insert(bundleID)

            Task { @MainActor [weak self] in
                let icon = try? await app.loadIcon()
                guard let self = self else { return }
                self.loadingIcons.remove(bundleID)
                if let icon = icon { self.icons[bundleID] = icon }
            }
        }

        // App IDs registered in the last 7 days (free App IDs expire after 7 days).
        if let team = DatabaseManager.shared.activeTeam(in: context)
        {
            let isFree = (team.type == .free)
            if self.isFreeAccount != isFree { self.isFreeAccount = isFree }

            let request = AppID.fetchRequest() as NSFetchRequest<AppID>
            request.predicate = NSPredicate(format: "%K == %@ AND %K > %@",
                                            #keyPath(AppID.team), team,
                                            #keyPath(AppID.expirationDate), Date() as NSDate)
            let count = try? context.count(for: request)
            if self.recentAppIDCount != count { self.recentAppIDCount = count }
        }
        else if self.recentAppIDCount != nil
        {
            self.recentAppIDCount = nil
        }

        // Latest news from added sources.
        // ("isSilent" only means "no push notification", silent items are still shown.)
        let newsRequest = NewsItem.fetchRequest() as NSFetchRequest<NewsItem>
        newsRequest.sortDescriptors = [NSSortDescriptor(key: #keyPath(NewsItem.date), ascending: false)]
        newsRequest.fetchLimit = 3
        let newsItems = (try? context.fetch(newsRequest)) ?? []
        let news = newsItems.map { item in
            HomeNewsInfo(
                id: (item.sourceIdentifier ?? "") + "|" + item.identifier,
                title: item.title,
                caption: item.caption,
                date: item.date,
                url: item.externalURL
            )
        }
        if self.news != news { self.news = news }
    }
}

// MARK: - Formatting

enum HomeFormat
{
    /// Russian plural form: 1 приложение, 2 приложения, 5 приложений.
    static func plural(_ number: Int, _ one: String, _ few: String, _ many: String) -> String
    {
        let mod10 = number % 10
        let mod100 = number % 100
        if mod10 == 1 && mod100 != 11 { return one }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return few }
        return many
    }

    static func remaining(_ interval: TimeInterval) -> String
    {
        guard interval > 0 else { return "истекла" }

        let totalHours = Int(interval / 3600)
        let days = totalHours / 24
        let hours = totalHours % 24
        if days > 0 { return "\(days) дн. \(hours) ч" }
        if totalHours > 0 { return "\(totalHours) ч" }
        return "\(max(Int(interval / 60), 1)) мин"
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMMM, HH:mm"
        return formatter
    }()

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMMM yyyy"
        return formatter
    }()

    static func date(_ date: Date) -> String
    {
        self.dateFormatter.string(from: date)
    }

    static func shortDate(_ date: Date) -> String
    {
        self.shortDateFormatter.string(from: date)
    }

    /// "mu***@gmail.com" — so screenshots of Home don't show the full Apple ID.
    static func maskedEmail(_ email: String) -> String
    {
        guard let at = email.firstIndex(of: "@") else { return email }
        let name = email[..<at]
        let domain = email[at...]
        return String(name.prefix(2)) + "***" + String(domain)
    }

    static var greeting: String {
        switch Calendar.current.component(.hour, from: Date())
        {
        case 5..<12: return "Доброе утро"
        case 12..<18: return "Добрый день"
        case 18..<23: return "Добрый вечер"
        default: return "Доброй ночи"
        }
    }

    static var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        if let build = build, build != version { return "\(version) (\(build))" }
        return version
    }
}

// MARK: - Home

struct HomeView: View
{
    let actions: HomeActions

    @StateObject private var model = HomeModel()
    @State private var pendingAlert: HomeAlert?
    @State private var expandedTip: Int?

    private static let telegramURL = URL(string: "https://t.me/MukaIPA")!

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                HomeHeader(readyCount: self.model.readyCount, total: 3)
                self.statusSection
                self.actionsSection
                self.signaturesSection
                self.liveContainerSection
                self.limitsSection
                if !self.model.news.isEmpty
                {
                    self.newsSection
                }
                self.tipsSection
                self.telegramSection
                self.footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            // The refresh action is not guaranteed to run on the main thread; the model must be.
            await MainActor.run { self.model.refresh() }
        }
        .environment(\.colorScheme, .dark)
        .onAppear { self.model.start() }
        .onDisappear { self.model.stop() }
        .alert(self.pendingAlert?.title ?? "", isPresented: self.isAlertPresented, presenting: self.pendingAlert) { alert in
            switch alert
            {
            case .needsPairing:
                SwiftUI.Button("Добавить файл") { self.actions.addPairingFile() }
                SwiftUI.Button("Отмена", role: .cancel) {}

            case .needsVPN(let next):
                SwiftUI.Button(self.vpnAlertActionTitle) { self.openVPN() }
                SwiftUI.Button("Всё равно продолжить") { self.perform(next, checked: true) }
                SwiftUI.Button("Отмена", role: .cancel) {}
            }
        } message: { alert in
            Text(alert.message)
        }
    }

    private var isAlertPresented: Binding<Bool> {
        Binding(
            get: { self.pendingAlert != nil },
            set: { isPresented in
                if !isPresented { self.pendingAlert = nil }
            }
        )
    }

    // MARK: Sections

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader(title: "СИСТЕМА")

            VStack(spacing: 0) {
                HomeStatusLine(
                    icon: "doc.badge.gearshape.fill",
                    title: "Файл сопряжения",
                    detail: self.model.hasPairingFile ? "Загружен — iPhone сопряжён" : "Нужен для установки и продления",
                    level: self.model.hasPairingFile ? .ok : .error,
                    actionTitle: self.model.hasPairingFile ? nil : "Добавить",
                    action: self.actions.addPairingFile
                )

                HomeDivider()

                HomeStatusLine(
                    icon: "bolt.horizontal.fill",
                    title: "LocalDevVPN",
                    detail: self.vpnDetail,
                    level: self.model.isVPNConnected ? .ok : .warning,
                    actionTitle: self.model.isVPNConnected ? nil : (self.model.isVPNInstalled ? "Включить" : "Скачать"),
                    action: self.openVPN
                )

                HomeDivider()

                HomeStatusLine(
                    icon: "person.crop.circle.fill",
                    title: "Apple ID",
                    detail: self.appleIDDetail,
                    level: self.model.isAuthenticated ? .ok : .warning,
                    actionTitle: self.model.isAuthenticated ? nil : "Войти",
                    action: self.actions.signIn
                )
            }
            .padding(.vertical, -6)
            .mukaCard(cornerRadius: 20)
        }
    }

    private var vpnAlertActionTitle: String {
        self.model.isVPNInstalled ? "Включить VPN" : "Скачать LocalDevVPN"
    }

    private var vpnDetail: String {
        if self.model.isVPNConnected { return "Туннель активен" }
        if self.model.isVPNInstalled { return "Выключен — включите перед установкой" }
        return "Не установлен — скачайте из App Store"
    }

    private var appleIDDetail: String {
        guard self.model.isAuthenticated else { return "Нужен для подписи приложений" }
        guard let appleID = self.model.appleID else { return "Вход выполнен" }
        return HomeFormat.maskedEmail(appleID) + (self.model.isFreeAccount ? " · бесплатный" : "")
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader(title: "БЫСТРЫЕ ДЕЙСТВИЯ")

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                HomeActionTile(icon: "square.and.arrow.down.fill", title: "Установить IPA", subtitle: "Из «Файлов» или по ссылке", isPrimary: true) {
                    self.perform(.install)
                }
                HomeActionTile(icon: "arrow.triangle.2.circlepath", title: "Продлить всё", subtitle: "Обновить подписи на 7 дней") {
                    self.perform(.refresh)
                }
                HomeActionTile(icon: "square.grid.2x2.fill", title: "Мои приложения", subtitle: self.appsCountText) {
                    self.actions.openMyApps()
                }
                HomeActionTile(icon: "wand.and.stars", title: "Мастер настройки", subtitle: "Пройти шаги заново") {
                    self.actions.openSetup()
                }
            }
        }
    }

    private var appsCountText: String {
        let count = self.model.apps.count
        return "\(count) " + HomeFormat.plural(count, "приложение", "приложения", "приложений")
    }

    private var signaturesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader(title: "ПОДПИСИ", trailing: self.model.apps.isEmpty ? nil : "сначала истекающие")

            VStack(spacing: 0) {
                if self.model.apps.isEmpty
                {
                    HStack(spacing: 14) {
                        Image(systemName: "tray")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.5))
                        Text("Пока нет установленных приложений. Нажмите «Установить IPA», чтобы добавить первое.")
                            .font(.subheadline)
                            .foregroundColor(Color.white.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 6)
                }
                else
                {
                    ForEach(Array(self.model.apps.enumerated()), id: \.element.id) { index, app in
                        if index > 0
                        {
                            HomeDivider()
                        }
                        SignatureRow(app: app, icon: self.model.icons[app.id], now: self.model.now)
                    }
                }
            }
            .mukaCard(cornerRadius: 20)
        }
    }

    private var liveContainerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader(title: "LIVECONTAINER", trailing: "без лимита приложений")

            VStack(alignment: .leading, spacing: 0) {
                HomeStatusLine(
                    icon: "shippingbox.fill",
                    title: "LiveContainer",
                    detail: self.liveContainerDetail,
                    level: self.model.isLiveContainerInstalled && !self.liveContainerHasUpdate ? .ok : .warning,
                    actionTitle: self.liveContainerActionTitle,
                    action: { self.perform(.installLiveContainer) }
                )

                if self.model.isLiveContainerInstalled
                {
                    HomeDivider()

                    HomeStatusLine(
                        icon: "key.fill",
                        title: "Сертификат",
                        detail: self.model.liveContainerNeedsCertificate
                            ? "Передайте, чтобы LiveContainer мог подписывать приложения"
                            : "Передан — LiveContainer подписывает приложения",
                        level: self.model.liveContainerNeedsCertificate ? .warning : .ok,
                        actionTitle: self.model.liveContainerNeedsCertificate ? "Передать" : nil,
                        action: { MainActor.assumeIsolated { _ = MukaLiveContainer.sendCertificate() } }
                    )
                }

                MukaInfoLine(icon: "info.circle.fill", text: self.model.isLiveContainerInstalled
                    ? "При установке IPA выберите «В LiveContainer» — приложение не займёт место из 3. LiveContainer продлевается вместе с остальными."
                    : "Одно приложение, внутри которого запускается сколько угодно IPA. Скачивается с официальной страницы на GitHub.")
                    .padding(.top, 8)
            }
            .mukaCard(cornerRadius: 20)
        }
    }

    private var liveContainerHasUpdate: Bool {
        guard let installed = self.model.liveContainerVersion, let latest = self.model.liveContainerLatest else { return false }
        return MukaLiveContainer.isNewer(latest, than: installed)
    }

    private var liveContainerDetail: String {
        guard self.model.isLiveContainerInstalled else { return "Не установлен" }
        let version = self.model.liveContainerVersion.map { "Версия \($0)" } ?? "Установлен"
        if self.liveContainerHasUpdate, let latest = self.model.liveContainerLatest { return version + " · доступна \(latest)" }
        return version + " · актуальная"
    }

    private var liveContainerActionTitle: String? {
        if !self.model.isLiveContainerInstalled { return "Установить" }
        if self.liveContainerHasUpdate { return "Обновить" }
        return nil
    }

    private var limitsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader(title: self.model.isFreeAccount ? "ЛИМИТЫ БЕСПЛАТНОГО APPLE ID" : "ЛИМИТЫ APPLE ID")

            VStack(alignment: .leading, spacing: 16) {
                if self.model.isFreeAccount
                {
                    LimitMeter(
                        icon: "square.stack.3d.up.fill",
                        title: "Приложения",
                        value: self.model.apps.count,
                        limit: 3,
                        note: "Одновременно активны, включая сам mukaIPA"
                    )

                    LimitMeter(
                        icon: "number",
                        title: "App ID за 7 дней",
                        value: self.model.recentAppIDCount ?? 0,
                        limit: 10,
                        note: self.model.recentAppIDCount == nil
                            ? "Появится после входа в Apple ID"
                            : "Каждое приложение и его расширения занимают App ID. Каждый освобождается через 7 дней. \(MukaAppIDReserve.reservedCount) — резерв для продления mukaIPA."
                    )
                }
                else
                {
                    MukaInfoLine(icon: "checkmark.seal.fill", text: "Платный аккаунт разработчика: лимит 3 приложений и 7-дневная подпись не действуют.", tint: MukaTheme.okColor)
                }

                MukaInfoLine(icon: "clock.fill", text: "Подпись бесплатного аккаунта живёт 7 дней. Продлевайте заранее — приложение с истёкшей подписью не откроется.")
            }
            .mukaCard(cornerRadius: 20)
        }
    }

    private var newsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader(title: "НОВОСТИ")

            VStack(spacing: 10) {
                ForEach(self.model.news) { item in
                    NewsCard(item: item)
                }
            }
        }
    }

    private var tipsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomeSectionHeader(title: "ПОМОЩЬ")

            VStack(spacing: 0) {
                ForEach(HomeTip.all) { tip in
                    if tip.id > 0
                    {
                        HomeDivider()
                    }
                    TipRow(tip: tip, isExpanded: self.expandedTip == tip.id) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            self.expandedTip = (self.expandedTip == tip.id) ? nil : tip.id
                        }
                    }
                }
            }
            .padding(.vertical, -6)
            .mukaCard(cornerRadius: 20)
        }
    }

    private var telegramSection: some View {
        SwiftUI.Button(action: { UIApplication.shared.open(Self.telegramURL) }) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [Color(red: 64 / 255, green: 190 / 255, blue: 250 / 255), Color(red: 34 / 255, green: 158 / 255, blue: 217 / 255)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                        .offset(x: -1, y: 1)
                }
                .frame(width: 46, height: 46)
                .shadow(color: Color(red: 34 / 255, green: 158 / 255, blue: 217 / 255).opacity(0.5), radius: 8)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Канал mukaIPA в Telegram")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Text("Новости, обновления и помощь")
                        .font(.footnote)
                        .foregroundColor(Color.white.opacity(0.65))
                }

                Spacer(minLength: 8)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.6))
            }
            .mukaCard(cornerRadius: 20)
        }
        .buttonStyle(HomePressStyle())
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("mukaIPA " + HomeFormat.versionText)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(Color.white.opacity(0.45))
            Text("Основано на SideStore · AGPL-3.0")
                .font(.system(size: 11))
                .foregroundColor(Color.white.opacity(0.35))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // MARK: Actions

    private func perform(_ action: HomeAlert.NextAction, checked: Bool = false)
    {
        if !checked
        {
            // Check the setup first, so the user gets a clear hint instead of a cryptic error.
            if !self.model.hasPairingFile
            {
                self.pendingAlert = .needsPairing
                return
            }
            if !self.model.isVPNConnected
            {
                self.pendingAlert = .needsVPN(action)
                return
            }
        }

        switch action
        {
        case .install: self.actions.installIPA()
        case .refresh: self.actions.refreshAll()
        case .installLiveContainer: self.actions.installLiveContainer()
        }
    }

    private func openVPN()
    {
        let url = self.model.isVPNInstalled ? MukaStatusCheck.localDevVPNConnectURL : MukaStatusCheck.localDevVPNAppStoreURL
        UIApplication.shared.open(url)
    }
}

// MARK: - Alerts

private enum HomeAlert: Identifiable
{
    enum NextAction
    {
        case install
        case refresh
        case installLiveContainer
    }

    case needsPairing
    case needsVPN(NextAction)

    var id: String {
        switch self
        {
        case .needsPairing: return "pairing"
        case .needsVPN: return "vpn"
        }
    }

    var title: String {
        switch self
        {
        case .needsPairing: return "Нет файла сопряжения"
        case .needsVPN: return "LocalDevVPN не включён"
        }
    }

    var message: String {
        switch self
        {
        case .needsPairing:
            return "Без файла сопряжения mukaIPA не сможет устанавливать и продлевать приложения. Добавьте его — это нужно сделать один раз. Как его получить — в разделе «Помощь» внизу главной."
        case .needsVPN:
            return "Для установки и продления нужен включённый LocalDevVPN. Включите его и вернитесь в mukaIPA."
        }
    }
}

// MARK: - Pieces

private struct HomeHeader: View
{
    let readyCount: Int
    let total: Int

    private var statusText: String {
        if self.readyCount >= self.total { return "Всё готово к установке" }
        return "Осталось настроить: \(self.total - self.readyCount) из \(self.total)"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(HomeFormat.greeting.uppercased())
                    .mukaCaption()

                Text("mukaIPA")
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: MukaTheme.redColor.opacity(0.6), radius: 12)

                Text(self.statusText)
                    .font(.subheadline)
                    .foregroundColor(Color.white.opacity(0.72))
            }

            Spacer(minLength: 8)

            ReadinessRing(value: self.readyCount, total: self.total)
        }
        .padding(.top, 4)
    }
}

private struct ReadinessRing: View
{
    let value: Int
    let total: Int

    private var fraction: CGFloat {
        self.total > 0 ? CGFloat(self.value) / CGFloat(self.total) : 0
    }

    private var color: Color {
        self.value == self.total ? MukaTheme.okColor : MukaTheme.redColor
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.1), lineWidth: 8)

            Circle()
                .trim(from: 0, to: self.fraction)
                .stroke(self.color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: self.color.opacity(0.7), radius: 6)
                .animation(.easeInOut(duration: 0.6), value: self.fraction)

            VStack(spacing: 0) {
                Text(verbatim: "\(self.value)/\(self.total)")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("готово")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.6))
            }
        }
        .frame(width: 78, height: 78)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Настроено \(self.value) из \(self.total)"))
    }
}

private struct HomeSectionHeader: View
{
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(self.title)
                .mukaCaption()
            Spacer(minLength: 8)
            if let trailing = self.trailing
            {
                Text(trailing)
                    .font(.caption)
                    .foregroundColor(Color.white.opacity(0.45))
            }
        }
        .padding(.horizontal, 4)
    }
}

private struct HomeDivider: View
{
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }
}

private struct HomeStatusLine: View
{
    let icon: String
    let title: String
    let detail: String
    let level: MukaStatusLevel
    let actionTitle: String?
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(self.level.color.opacity(0.18))
                Image(systemName: self.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(self.level.color)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(self.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                Text(self.detail)
                    .font(.footnote)
                    .foregroundColor(Color.white.opacity(0.65))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if let actionTitle = self.actionTitle
            {
                SwiftUI.Button(action: self.action) {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(MukaTheme.redColor))
                        .shadow(color: MukaTheme.redColor.opacity(0.5), radius: 6)
                }
                .buttonStyle(HomePressStyle())
            }
            else
            {
                Image(systemName: self.level.badge)
                    .font(.system(size: 21))
                    .foregroundColor(self.level.color)
            }
        }
        .padding(.vertical, 12)
    }
}

private struct HomeActionTile: View
{
    let icon: String
    let title: String
    let subtitle: String
    var isPrimary: Bool = false
    let action: () -> Void

    var body: some View {
        SwiftUI.Button(action: self.action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: self.icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(self.isPrimary ? .white : MukaTheme.redColor)
                    .frame(width: 42, height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(self.isPrimary ? Color.white.opacity(0.18) : MukaTheme.redColor.opacity(0.15))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(self.title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(self.subtitle)
                        .font(.caption)
                        .foregroundColor(Color.white.opacity(self.isPrimary ? 0.85 : 0.6))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .padding(14)
            .background(self.tileBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(self.isPrimary ? Color.white.opacity(0.22) : MukaTheme.redColor.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: self.isPrimary ? MukaTheme.redColor.opacity(0.45) : .clear, radius: 12, x: 0, y: 6)
        }
        .buttonStyle(HomePressStyle())
    }

    @ViewBuilder
    private var tileBackground: some View {
        if self.isPrimary
        {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [MukaTheme.redColor, MukaTheme.deepRedColor], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        else
        {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.5))
        }
    }
}

private struct HomePressStyle: ButtonStyle
{
    func makeBody(configuration: Configuration) -> some View
    {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

private struct SignatureRow: View
{
    let app: HomeAppInfo
    let icon: UIImage?
    let now: Date

    private var remaining: TimeInterval {
        self.app.expirationDate.timeIntervalSince(self.now)
    }

    private var fraction: CGFloat {
        let total = max(self.app.expirationDate.timeIntervalSince(self.app.refreshedDate), 1)
        return CGFloat(min(max(self.remaining / total, 0), 1))
    }

    private var level: MukaStatusLevel {
        if self.remaining <= 0 { return .error }
        if self.remaining < 2 * 24 * 3600 { return .warning }
        return .ok
    }

    private var detailText: String {
        let version = "Версия " + self.app.version
        if self.remaining <= 0 { return version + " · подпись истекла, продлите" }
        return version + " · до " + HomeFormat.date(self.app.expirationDate)
    }

    var body: some View {
        HStack(spacing: 12) {
            HomeAppIcon(image: self.icon, name: self.app.name)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(self.app.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    if self.app.isMukaIPA
                    {
                        Text("ЭТО ПРИЛОЖЕНИЕ")
                            .font(.system(size: 9, weight: .heavy, design: .monospaced))
                            .foregroundColor(MukaTheme.redColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().stroke(MukaTheme.redColor.opacity(0.6), lineWidth: 1))
                            .fixedSize()
                    }

                    Spacer(minLength: 6)

                    Text(HomeFormat.remaining(self.remaining))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundColor(self.level.color)
                        .fixedSize()
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: [self.level.color.opacity(0.6), self.level.color], startPoint: .leading, endPoint: .trailing))
                            .frame(width: self.fraction > 0 ? max(proxy.size.width * self.fraction, 6) : 0)
                            .shadow(color: self.level.color.opacity(0.6), radius: 4)
                    }
                }
                .frame(height: 6)

                Text(self.detailText)
                    .font(.caption2)
                    .foregroundColor(Color.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

private struct HomeAppIcon: View
{
    let image: UIImage?
    let name: String

    var body: some View {
        ZStack {
            if let image = self.image
            {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
            else
            {
                LinearGradient(colors: [MukaTheme.redColor, MukaTheme.deepRedColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(String(self.name.prefix(1)).uppercased())
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
            }
        }
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

private struct LimitMeter: View
{
    let icon: String
    let title: String
    let value: Int
    let limit: Int
    let note: String

    private var color: Color {
        if self.value >= self.limit { return MukaTheme.redColor }
        if Double(self.value) / Double(self.limit) >= 0.66 { return MukaTheme.warnColor }
        return MukaTheme.okColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: self.icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(MukaTheme.redColor)
                    .frame(width: 22)
                Text(self.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Spacer(minLength: 8)
                Text(verbatim: "\(self.value) / \(self.limit)")
                    .font(.system(size: 15, weight: .heavy, design: .monospaced))
                    .foregroundColor(self.color)
            }

            HStack(spacing: 4) {
                ForEach(0 ..< self.limit, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(index < self.value ? self.color : Color.white.opacity(0.1))
                        .frame(height: 8)
                }
            }

            Text(self.note)
                .font(.caption)
                .foregroundColor(Color.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct NewsCard: View
{
    let item: HomeNewsInfo

    var body: some View {
        SwiftUI.Button(action: self.open) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(HomeFormat.shortDate(self.item.date).uppercased())
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundColor(MukaTheme.redColor)
                    Spacer()
                    if self.item.url != nil
                    {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Color.white.opacity(0.5))
                    }
                }
                Text(self.item.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.leading)
                Text(self.item.caption)
                    .font(.subheadline)
                    .foregroundColor(Color.white.opacity(0.72))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .mukaCard(cornerRadius: 18)
        }
        .buttonStyle(HomePressStyle())
        .disabled(self.item.url == nil)
    }

    private func open()
    {
        guard let url = self.item.url else { return }
        UIApplication.shared.open(url)
    }
}

private struct HomeTip: Identifiable
{
    let id: Int
    let icon: String
    let title: String
    let text: String

    static let all: [HomeTip] = [
        HomeTip(id: 0, icon: "doc.badge.gearshape.fill", title: "Как сделать файл сопряжения",
                text: "Делается один раз на компьютере (Windows или Mac), дальше компьютер не нужен.\n\n1. На компьютере установите iTunes (на Windows) и бесплатную программу iloader с github.com/nab138/iloader.\n2. Подключите iPhone кабелем, разблокируйте его, нажмите «Доверять» и введите код.\n3. В iloader откройте раздел файла сопряжения (Pairing File) и нажмите «Place» рядом с mukaIPA — файл сам попадёт в приложение. Если mukaIPA нет в списке, сохраните файл и добавьте его здесь кнопкой «Добавить» в блоке «Система» (можно переслать себе через Telegram или AirDrop).\n4. На iOS 26.4 и новее нужен файл Remote Pairing — iloader делает его сам.\n5. Включите LocalDevVPN — на главной появится зелёная галочка.\n\nФайл нужно сделать заново после сброса или обновления iPhone, если mukaIPA пишет, что сопряжение недействительно."),
        HomeTip(id: 1, icon: "exclamationmark.triangle.fill", title: "Ошибка «максимум приложений»",
                text: "Бесплатный Apple ID разрешает только 3 приложения одновременно (включая mukaIPA). Удалите лишнее или деактивируйте его в «Мои приложения», затем повторите установку. Или ставьте приложения в LiveContainer — там лимита нет."),
        HomeTip(id: 2, icon: "bolt.horizontal.fill", title: "Не устанавливается или не продлевается",
                text: "Включите LocalDevVPN и проверьте, что файл сопряжения создан именно для этого iPhone. После перезагрузки iPhone VPN нужно включить снова."),
        HomeTip(id: 3, icon: "calendar.badge.clock", title: "Приложение перестало открываться",
                text: "Скорее всего, закончилась 7-дневная подпись. Нажмите «Продлить всё» — данные приложения при этом сохранятся."),
        HomeTip(id: 4, icon: "iphone", title: "Режим разработчика (iOS 16 и новее)",
                text: "После первой установки откройте Настройки → Конфиденциальность и безопасность → Режим разработчика, включите его и перезагрузите iPhone."),
        HomeTip(id: 5, icon: "person.badge.key.fill", title: "Какой Apple ID использовать",
                text: "Лучше завести отдельный бесплатный Apple ID только для подписи. Вход выполняется через серверы Apple."),
    ]
}

private struct TipRow: View
{
    let tip: HomeTip
    let isExpanded: Bool
    let onTap: () -> Void

    var body: some View {
        SwiftUI.Button(action: self.onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Image(systemName: self.tip.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(MukaTheme.redColor)
                        .frame(width: 24)
                    Text(self.tip.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.5))
                        .rotationEffect(.degrees(self.isExpanded ? 180 : 0))
                }

                if self.isExpanded
                {
                    Text(self.tip.text)
                        .font(.subheadline)
                        .foregroundColor(Color.white.opacity(0.75))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 36)
                        .transition(.opacity)
                }
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
