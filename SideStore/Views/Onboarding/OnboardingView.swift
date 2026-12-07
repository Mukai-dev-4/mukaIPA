//
//  OnboardingView.swift
//  SideStore
//
//  Created by SternXD on 9/13/26.
//  Copyright © 2026 SideStore. All rights reserved.
//
//  mukaIPA: red/black "digital" restyle with Russian texts. Onboarding is shown only once:
//  the flag is saved as soon as it appears, and every step can be skipped
//  (everything can be finished later from the Home tab).
//

import Minimuxer
import SwiftUI
import UniformTypeIdentifiers

struct OnboardingView: View {
    var onFinish: (() -> Void)? = nil
    @State private var currentStep = OnboardingView.initialStep
    @State private var isMovingForward = true
    @State private var didFinish = false
    private let totalSteps = 5

    private var isLastStep: Bool { currentStep == totalSteps - 1 }
    private var canGoBack: Bool { currentStep > 0 && !isLastStep }

    private static var initialStep: Int {
        #if targetEnvironment(simulator)
        // CI preview screenshots only (never in device builds): open the requested step.
        return min(max(UserDefaults.standard.integer(forKey: "mukaPreviewOnboardingStep"), 0), 4)
        #else
        return 0
        #endif
    }

    var body: some View {
        ZStack {
            MukaAnimatedBackground()
                .ignoresSafeArea()

            LinearGradient(
                colors: [Color.black.opacity(0.25), Color.black.opacity(0.7)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                ZStack {
                    stepView
                        .id(currentStep)
                        .transition(stepTransition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
        }
        .environment(\.colorScheme, .dark)
        #if !os(tvOS)
        .simultaneousGesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                // Swipe right to go back (only clearly horizontal swipes, so scrolling still works).
                guard abs(value.translation.width) > abs(value.translation.height) * 1.6 else { return }
                if value.translation.width > 80 {
                    goBack()
                }
            }
        )
        #endif
        .onAppear {
            // Shown only once: even if mukaIPA is closed halfway through,
            // the next launch goes straight to the main menu.
            UserDefaults.standard.hasCompletedOnboarding = true
        }
    }

    @ViewBuilder
    private var stepView: some View {
        switch currentStep {
        case 0: WelcomeStep(onNext: goForward)
        case 1: PairingFileStep(onNext: goForward)
        case 2: LocalDevVPNStep(onNext: goForward)
        case 3: AppleIDStep(onNext: goForward)
        default: CompleteStep(onFinish: complete)
        }
    }

    private var stepTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: isMovingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: isMovingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            SwiftUI.Button(action: goBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            }
            .opacity(canGoBack ? 1 : 0)
            .disabled(!canGoBack)
            .accessibilityLabel(Text("Назад"))

            HStack(spacing: 6) {
                ForEach(0 ..< totalSteps, id: \.self) { index in
                    Capsule()
                        .fill(index <= currentStep ? MukaTheme.redColor : Color.white.opacity(0.15))
                        .frame(height: 4)
                        .shadow(color: index == currentStep ? MukaTheme.redColor.opacity(0.9) : .clear, radius: 4)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.3), value: currentStep)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Шаг \(currentStep + 1) из \(totalSteps)"))

            SwiftUI.Button(action: complete) {
                Text("Пропустить")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .overlay(Capsule().stroke(MukaTheme.redColor.opacity(0.55), lineWidth: 1))
            }
            .opacity(isLastStep ? 0 : 1)
            .disabled(isLastStep)
        }
        .frame(height: 44)
    }

    private func move(to step: Int) {
        let forward = step > currentStep
        if forward != isMovingForward {
            // Update the direction first so both the leaving and the arriving page slide the same way.
            isMovingForward = forward
            Task { @MainActor in
                withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) {
                    currentStep = step
                }
            }
        } else {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) {
                currentStep = step
            }
        }
    }

    private func goForward() {
        guard currentStep < totalSteps - 1 else { return }
        move(to: currentStep + 1)
    }

    private func goBack() {
        guard canGoBack else { return }
        move(to: currentStep - 1)
    }

    private func complete() {
        guard !didFinish else { return }
        didFinish = true
        UserDefaults.standard.hasCompletedOnboarding = true
        UserDefaults.standard.synchronize()
        onFinish?()
    }
}

// MARK: - Page layout

/// Common page layout: hero, caption, title, subtitle and content scroll;
/// the action buttons stay pinned to the bottom.
private struct OnboardingPage<Hero: View, Content: View, Actions: View>: View {
    let caption: String
    let title: String
    let subtitle: String
    let hero: Hero
    let content: Content
    let actions: Actions

    init(
        caption: String,
        title: String,
        subtitle: String,
        @ViewBuilder hero: () -> Hero,
        @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions
    ) {
        self.caption = caption
        self.title = title
        self.subtitle = subtitle
        self.hero = hero()
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 20) {
                        hero

                        VStack(spacing: 10) {
                            Text(caption)
                                .mukaCaption()

                            Text(title)
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.7)

                            Text(subtitle)
                                .font(.subheadline)
                                .foregroundColor(Color.white.opacity(0.72))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        content
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .frame(maxWidth: 480)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
            }

            VStack(spacing: 10) {
                actions
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
    }
}

private struct FeatureCard: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(MukaTheme.redColor)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(MukaTheme.redColor.opacity(0.15))
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Text(text)
                    .font(.footnote)
                    .foregroundColor(Color.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .mukaCard(cornerRadius: 18)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Steps

private struct WelcomeStep: View {
    let onNext: () -> Void

    private var appIcon: UIImage? {
        UIImage(named: "AppIcon") ?? UIImage(named: "AppIcon60x60")
    }

    var body: some View {
        OnboardingPage(
            caption: "ДОБРО ПОЖАЛОВАТЬ",
            title: "mukaIPA",
            subtitle: "Установка и продление IPA прямо на iPhone — без компьютера под рукой."
        ) {
            MukaHeroIcon(systemName: "app.fill", image: appIcon, size: 104)
        } content: {
            VStack(spacing: 12) {
                FeatureCard(
                    icon: "square.and.arrow.down.on.square.fill",
                    title: "Свои IPA без ПК",
                    text: "Выберите .ipa в «Файлах» — mukaIPA сам подпишет и установит его."
                )
                FeatureCard(
                    icon: "arrow.triangle.2.circlepath",
                    title: "Продление в один тап",
                    text: "Подпись бесплатного аккаунта живёт 7 дней. Продлевайте все приложения одной кнопкой."
                )
                FeatureCard(
                    icon: "lock.shield.fill",
                    title: "Ваш Apple ID",
                    text: "Приложения подписываются вашим бесплатным Apple ID, вход идёт через серверы Apple."
                )
            }
        } actions: {
            SwiftUI.Button(action: onNext) {
                HStack(spacing: 8) {
                    Text("Начать настройку")
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(MukaPrimaryButtonStyle())
        }
    }
}

private struct PairingFileStep: View {
    let onNext: () -> Void
    @State private var hasPairingFile = PairingFileManager.shared.hasPairingFile()
    @State private var isShowingFilePicker = false
    @State private var errorMessage: String? = nil

    private let contentTypes: [UTType] = PairingFileManager.supportedContentTypes

    var body: some View {
        OnboardingPage(
            caption: "ШАГ 1 ИЗ 3",
            title: "Файл сопряжения",
            subtitle: "Нужен один раз: через него mukaIPA общается со службами iPhone и может устанавливать приложения."
        ) {
            MukaHeroIcon(
                systemName: hasPairingFile ? "checkmark.seal.fill" : "doc.badge.gearshape.fill",
                tint: hasPairingFile ? MukaTheme.okColor : MukaTheme.redColor
            )
        } content: {
            VStack(spacing: 12) {
                if hasPairingFile {
                    MukaStatusRow(
                        icon: "doc.fill",
                        title: "Файл загружен",
                        detail: "Сопряжение настроено — можно идти дальше.",
                        level: .ok
                    )
                    .mukaCard(cornerRadius: 18)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("КАК ПОЛУЧИТЬ ФАЙЛ").mukaCaption()
                        MukaNumberedStep(number: 1, text: "Подключите iPhone к компьютеру кабелем и нажмите «Доверять».")
                        MukaNumberedStep(number: 2, text: "Создайте файл сопряжения программой для ПК (например, iloader или JitterbugPair).")
                        MukaNumberedStep(number: 3, text: "Перекиньте файл .mobiledevicepairing или .plist на iPhone — в «Файлы», через AirDrop или Telegram.")
                        MukaNumberedStep(number: 4, text: "Нажмите «Выбрать файл» и укажите его.")
                    }
                    .mukaCard(cornerRadius: 18)
                }

                if let errorMessage {
                    MukaErrorBanner(text: errorMessage)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: hasPairingFile)
        } actions: {
            #if !os(tvOS)
            if hasPairingFile {
                SwiftUI.Button(action: onNext) {
                    HStack(spacing: 8) {
                        Text("Продолжить")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(MukaPrimaryButtonStyle())

                SwiftUI.Button(action: { isShowingFilePicker = true }) {
                    Label("Выбрать другой файл", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(MukaSecondaryButtonStyle())
            } else {
                SwiftUI.Button(action: { isShowingFilePicker = true }) {
                    Label("Выбрать файл", systemImage: "folder.fill")
                }
                .buttonStyle(MukaPrimaryButtonStyle())

                SwiftUI.Button(action: onNext) {
                    Text("Настроить позже")
                }
                .buttonStyle(MukaTextButtonStyle())
            }
            #else
            SwiftUI.Button(action: onNext) {
                Text("Продолжить")
            }
            .buttonStyle(MukaPrimaryButtonStyle())
            #endif
        }
        #if !os(tvOS)
        .fileImporter(
            isPresented: $isShowingFilePicker,
            allowedContentTypes: contentTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let url = urls.first else { return }
                do {
                    try PairingFileManager.shared.importPairingFile(from: url)
                    hasPairingFile = true
                    errorMessage = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            case let .failure(error):
                errorMessage = error.localizedDescription
            }
        }
        #endif
    }
}

private struct LocalDevVPNStep: View {
    let onNext: () -> Void
    @State private var isConnected = false
    @State private var isInstalled = false
    @State private var errorMessage: String? = nil

    private var statusDetail: String {
        if isConnected { return "Туннель активен — всё готово." }
        if isInstalled { return "Нажмите «Включить VPN» и вернитесь сюда." }
        return "Сначала установите LocalDevVPN из App Store."
    }

    var body: some View {
        OnboardingPage(
            caption: "ШАГ 2 ИЗ 3",
            title: "LocalDevVPN",
            subtitle: "mukaIPA общается с iPhone через локальный VPN-туннель. Трафик не уходит в интернет — всё остаётся на устройстве."
        ) {
            MukaHeroIcon(
                systemName: "network",
                image: UIImage(named: "LocalDevVPN"),
                tint: isConnected ? MukaTheme.okColor : MukaTheme.redColor
            )
        } content: {
            VStack(spacing: 12) {
                MukaStatusRow(
                    icon: "bolt.horizontal.fill",
                    title: isConnected ? "VPN подключён" : "VPN не подключён",
                    detail: statusDetail,
                    level: isConnected ? .ok : .warning
                )
                .mukaCard(cornerRadius: 18)

                if !isConnected {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("КАК ВКЛЮЧИТЬ").mukaCaption()
                        MukaNumberedStep(number: 1, text: "Установите бесплатное приложение LocalDevVPN из App Store.")
                        MukaNumberedStep(number: 2, text: "Нажмите «Включить VPN» — откроется LocalDevVPN. Разрешите добавить VPN.")
                        MukaNumberedStep(number: 3, text: "Вернитесь в mukaIPA — статус обновится сам.")
                    }
                    .mukaCard(cornerRadius: 18)
                }

                if let errorMessage {
                    MukaErrorBanner(text: errorMessage)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: isConnected)
        } actions: {
            if isConnected {
                SwiftUI.Button(action: onNext) {
                    HStack(spacing: 8) {
                        Text("Продолжить")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(MukaPrimaryButtonStyle())
            } else {
                SwiftUI.Button(action: verifyVPN) {
                    Label("Включить VPN", systemImage: "bolt.horizontal.fill")
                }
                .buttonStyle(MukaPrimaryButtonStyle())

                if !isInstalled {
                    SwiftUI.Button(action: { UIApplication.shared.open(MukaStatusCheck.localDevVPNAppStoreURL) }) {
                        Label("Скачать LocalDevVPN", systemImage: "arrow.down.app.fill")
                    }
                    .buttonStyle(MukaSecondaryButtonStyle())
                }

                SwiftUI.Button(action: onNext) {
                    Text("Настроить позже")
                }
                .buttonStyle(MukaTextButtonStyle())
            }
        }
        .onAppear {
            checkStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // The tunnel may need a moment after returning from LocalDevVPN.
            checkStatus()
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                checkStatus()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                checkStatus()
            }
        }
    }

    private func checkStatus() {
        isInstalled = MukaStatusCheck.isLocalDevVPNInstalled
        isConnected = MukaStatusCheck.isVPNConnected()
        if isConnected || isInstalled {
            errorMessage = nil
        }
    }

    private func verifyVPN() {
        checkStatus()
        guard !isConnected else { return }

        errorMessage = nil
        UIApplication.shared.open(MukaStatusCheck.localDevVPNConnectURL, options: [:]) { success in
            if !success {
                errorMessage = "LocalDevVPN не установлен. Скачайте его из App Store — это бесплатно."
            }
        }
    }
}

private struct AppleIDStep: View {
    let onNext: () -> Void
    @State private var isAuthenticated = AuthManager.shared.isAuthenticated
    @State private var isSigningIn = false
    @State private var errorMessage: String? = nil

    var body: some View {
        OnboardingPage(
            caption: "ШАГ 3 ИЗ 3",
            title: "Apple ID",
            subtitle: "Бесплатный Apple ID нужен, чтобы создать сертификат разработчика и подписывать приложения."
        ) {
            MukaHeroIcon(
                systemName: isAuthenticated ? "person.crop.circle.badge.checkmark" : "person.crop.circle.fill",
                tint: isAuthenticated ? MukaTheme.okColor : MukaTheme.redColor
            )
        } content: {
            VStack(spacing: 12) {
                if isAuthenticated {
                    MukaStatusRow(
                        icon: "person.fill",
                        title: "Вход выполнен",
                        detail: AuthManager.shared.currentAppleID ?? "Apple ID подключён",
                        level: .ok
                    )
                    .mukaCard(cornerRadius: 18)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("ЛИМИТЫ БЕСПЛАТНОГО АККАУНТА").mukaCaption()
                    MukaInfoLine(icon: "square.stack.3d.up.fill", text: "До 3 приложений одновременно — включая сам mukaIPA.")
                    MukaInfoLine(icon: "clock.fill", text: "Подпись действует 7 дней, потом её нужно продлить.")
                    MukaInfoLine(icon: "number", text: "Не больше 10 App ID за 7 дней.")
                    MukaInfoLine(icon: "lightbulb.fill", text: "Совет: используйте отдельный Apple ID, а не основной.", tint: MukaTheme.warnColor)
                }
                .mukaCard(cornerRadius: 18)

                if let errorMessage {
                    MukaErrorBanner(text: errorMessage)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: isAuthenticated)
        } actions: {
            if isAuthenticated {
                SwiftUI.Button(action: onNext) {
                    HStack(spacing: 8) {
                        Text("Продолжить")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(MukaPrimaryButtonStyle())
            } else {
                SwiftUI.Button(action: signIn) {
                    HStack(spacing: 10) {
                        if isSigningIn {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        } else {
                            Image(systemName: "key.fill")
                        }
                        Text(isSigningIn ? "Входим…" : "Войти с Apple ID")
                    }
                }
                .buttonStyle(MukaPrimaryButtonStyle())
                .disabled(isSigningIn)

                SwiftUI.Button(action: onNext) {
                    Text("Настроить позже")
                }
                .buttonStyle(MukaTextButtonStyle())
                .disabled(isSigningIn)
            }
        }
    }

    private func signIn() {
        Task { @MainActor in
            isSigningIn = true
            errorMessage = nil
            defer { isSigningIn = false }

            do {
                _ = try await AuthManager.shared.signIn(
                    presentingViewController: UIApplication.shared.topViewController(),
                    skipResign: true,
                    skipHowTos: true
                )
                isAuthenticated = AuthManager.shared.isAuthenticated
            } catch {
                if !(error is CancellationError) {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

private struct CompleteStep: View {
    let onFinish: () -> Void
    @State private var hasPairingFile = PairingFileManager.shared.hasPairingFile()
    @State private var isAuthenticated = AuthManager.shared.isAuthenticated
    @State private var isVPNConnected = false

    private var isReady: Bool { hasPairingFile && isAuthenticated }

    var body: some View {
        OnboardingPage(
            caption: "ГОТОВО",
            title: isReady ? "Всё готово!" : "Почти готово",
            subtitle: isReady
                ? "mukaIPA настроен. Устанавливайте свои IPA и продлевайте подписи в пару касаний."
                : "Можно заходить. Всё недостающее видно на вкладке «Главная» — там же его можно настроить."
        ) {
            MukaHeroIcon(
                systemName: isReady ? "checkmark.seal.fill" : "exclamationmark.triangle.fill",
                tint: isReady ? MukaTheme.okColor : MukaTheme.warnColor
            )
        } content: {
            VStack(spacing: 14) {
                MukaStatusRow(
                    icon: "doc.badge.gearshape.fill",
                    title: "Файл сопряжения",
                    detail: hasPairingFile ? "Загружен" : "Нужен для установки и продления",
                    level: hasPairingFile ? .ok : .error
                )

                Divider().overlay(Color.white.opacity(0.08))

                MukaStatusRow(
                    icon: "bolt.horizontal.fill",
                    title: "LocalDevVPN",
                    detail: isVPNConnected ? "Подключён" : "Включайте перед установкой и продлением",
                    level: isVPNConnected ? .ok : .warning
                )

                Divider().overlay(Color.white.opacity(0.08))

                MukaStatusRow(
                    icon: "person.crop.circle.fill",
                    title: "Apple ID",
                    detail: isAuthenticated ? (AuthManager.shared.currentAppleID ?? "Вход выполнен") : "Можно войти позже на «Главной»",
                    level: isAuthenticated ? .ok : .warning
                )
            }
            .mukaCard(cornerRadius: 20)
        } actions: {
            SwiftUI.Button(action: onFinish) {
                HStack(spacing: 8) {
                    Text("Открыть mukaIPA")
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(MukaPrimaryButtonStyle())
        }
        .onAppear {
            hasPairingFile = PairingFileManager.shared.hasPairingFile()
            isAuthenticated = AuthManager.shared.isAuthenticated
            isVPNConnected = MukaStatusCheck.isVPNConnected()
        }
    }
}
