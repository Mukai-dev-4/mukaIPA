//
//  TabBarController.swift
//  AltStore
//
//  Created by Riley Testut on 9/19/19.
//  Copyright © 2019 Riley Testut. All rights reserved.
//

@preconcurrency import UIKit
import SwiftUI

extension TabBarController
{
    private enum Tab: Int, CaseIterable
    {
        case home // mukaIPA: the Home screen replaces the storyboard's News tab.
        case sources
        case browse
        case myApps
        case settings
    }
}

final class TabBarController: UITabBarController
{
    private var initialSegue: (identifier: String, sender: Any?)?
    
    private var _viewDidAppear = false
    
    private var sourcesViewController: SourcesViewController!

    // mukaIPA: tab to open once the tabs are loaded (an .ipa shared from another app during a cold launch).
    fileprivate var mukaPendingTabIndex: Int?

    required init?(coder aDecoder: NSCoder)
    {
        super.init(coder: aDecoder)
        
        NotificationCenter.default.addObserver(self, selector: #selector(TabBarController.importApp(_:)), name: AppDelegate.importAppDeepLinkNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(TabBarController.presentSources(_:)), name: AppDelegate.addSourceDeepLinkNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(TabBarController.openErrorLog(_:)), name: ToastView.openErrorLogNotification, object: nil)
    }
    
    override func viewDidLoad() 
    {
        super.viewDidLoad()
        debugLog("[TabBarController] viewDidLoad()")

        // mukaIPA: first tab is the Home screen (setup status, quick actions, signatures) instead of News.
        if var viewControllers = self.viewControllers, viewControllers.count > Tab.home.rawValue
        {
            viewControllers[Tab.home.rawValue] = self.makeHomeViewController()
            self.setViewControllers(viewControllers, animated: false)
        }

        let browseNavigationController = self.viewControllers![Tab.browse.rawValue] as! UINavigationController
        browseNavigationController.tabBarItem.image = UIImage(systemName: "bag")
        
        let sourcesNavigationController = self.viewControllers![Tab.sources.rawValue] as! UINavigationController
        self.sourcesViewController = sourcesNavigationController.viewControllers.first as? SourcesViewController

        // mukaIPA: one shared "digital" background behind every tab (tab lists are transparent).
        let background = MukaAnimatedBackgroundView(frame: self.view.bounds)
        self.view.insertSubview(background, at: 0)
        self.view.backgroundColor = MukaTheme.black
        for viewController in self.viewControllers ?? []
        {
            viewController.view.backgroundColor = .clear
        }

        // mukaIPA: Russian titles for storyboard texts (tabs, navigation titles).
        MukaLocalizer.localizeTabs(of: self)

        #if targetEnvironment(simulator)
        // mukaIPA preview screenshots (CI only, never in device builds): open the requested tab.
        if let tab = UserDefaults.standard.object(forKey: "mukaPreviewTab") as? Int,
           let count = self.viewControllers?.count, tab >= 0, tab < count
        {
            self.selectedIndex = tab
        }
        #endif

        if let tab = self.mukaPendingTabIndex
        {
            self.mukaPendingTabIndex = nil
            self.selectedIndex = tab
        }
    }
    
    override func viewDidAppear(_ animated: Bool)
    {
        super.viewDidAppear(animated)
        debugLog("[TabBarController] viewDidAppear() — TabBarController is now visible")
        
        _viewDidAppear = true
        
        if let (identifier, sender) = self.initialSegue
        {
            self.initialSegue = nil
            self.performSegue(withIdentifier: identifier, sender: sender)
        }

    }
    
    override func performSegue(withIdentifier identifier: String, sender: Any?)
    {
        guard _viewDidAppear else {
            self.initialSegue = (identifier, sender)
            return
        }
        
        super.performSegue(withIdentifier: identifier, sender: sender)
    }
}

extension TabBarController
{
    @objc func presentSources(_ sender: Any)
    {
        if let presentedViewController = self.presentedViewController
        {
            presentedViewController.dismiss(animated: true) {
                self.presentSources(sender)
            }
            
            return
        }
                
        if let notification = (sender as? Notification), let sourceURL = notification.userInfo?[AppDelegate.addSourceDeepLinkURLKey] as? URL
        {
            self.sourcesViewController?.deepLinkSourceURL = sourceURL
        }
        
        self.selectedIndex = Tab.sources.rawValue
    }
}

// MARK: - mukaIPA Home

private extension TabBarController
{
    func makeHomeViewController() -> UIViewController
    {
        var actions = HomeActions()
        actions.installIPA = { [weak self] in self?.mukaInstallIPA() }
        actions.refreshAll = { [weak self] in self?.mukaRefreshAllApps() }
        actions.openMyApps = { [weak self] in self?.selectedIndex = Tab.myApps.rawValue }
        actions.openSetup = { [weak self] in self?.mukaPresentSetup() }
        actions.addPairingFile = { [weak self] in self?.mukaAddPairingFile() }
        actions.signIn = { [weak self] in self?.mukaSignIn() }
        actions.installLiveContainer = { [weak self] in self?.mukaInstallLiveContainer() }

        let homeViewController = UIHostingController(rootView: HomeView(actions: actions))
        homeViewController.view.backgroundColor = .clear
        homeViewController.tabBarItem = UITabBarItem(title: "Главная", image: UIImage(systemName: "house"), selectedImage: UIImage(systemName: "house.fill"))
        return homeViewController
    }

    /// My Apps screen, scrolled back to its root.
    var mukaMyAppsViewController: MyAppsViewController? {
        guard let viewControllers = self.viewControllers, viewControllers.count > Tab.myApps.rawValue,
              let navigationController = viewControllers[Tab.myApps.rawValue] as? UINavigationController
        else { return nil }

        navigationController.popToRootViewController(animated: false)
        return navigationController.viewControllers.first as? MyAppsViewController
    }

    func mukaInstallIPA()
    {
        self.selectedIndex = Tab.myApps.rawValue
        guard let myAppsViewController = self.mukaMyAppsViewController else { return }
        myAppsViewController.loadViewIfNeeded()

        // Present once the tab switch has settled (on iPad the menu anchors to the "+" button).
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            myAppsViewController.mukaPresentInstallOptions()
        }
    }

    /// Downloads the latest LiveContainer from its official GitHub release and installs (or updates) it.
    func mukaInstallLiveContainer()
    {
        self.selectedIndex = Tab.myApps.rawValue
        guard let myAppsViewController = self.mukaMyAppsViewController else { return }
        myAppsViewController.loadViewIfNeeded()

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            myAppsViewController.mukaSideloadApp(at: MukaLiveContainer.downloadURL) { _ in
                NotificationCenter.default.post(name: .mukaHomeNeedsRefresh, object: nil)
            }
        }
    }

    func mukaRefreshAllApps()
    {
        self.selectedIndex = Tab.myApps.rawValue
        guard let myAppsViewController = self.mukaMyAppsViewController else { return }
        myAppsViewController.loadViewIfNeeded()

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            myAppsViewController.mukaRefreshAll()
        }
    }

    /// Runs the onboarding wizard again (pairing file, LocalDevVPN, Apple ID).
    func mukaPresentSetup()
    {
        let previousPairingFile = PairingFileManager.shared.fetchPairingFile()

        let setupView = OnboardingView(onFinish: { [weak self] in
            self?.dismiss(animated: true)

            // A pairing file chosen in the wizard is used right away.
            if let pairingFile = PairingFileManager.shared.fetchPairingFile(),
               pairingFile != previousPairingFile || !AppBootManager.shared.didAttemptMinimuxerStart
            {
                Task.detached {
                    await AppBootManager.shared.startMinimuxerIfNeeded(force: true)
                }
            }

            NotificationCenter.default.post(name: .mukaHomeNeedsRefresh, object: nil)
        })

        let hostingController = UIHostingController(rootView: setupView)
        hostingController.modalPresentationStyle = .fullScreen
        hostingController.view.backgroundColor = MukaTheme.black
        self.present(hostingController, animated: true)
    }

    func mukaAddPairingFile()
    {
        Task { @MainActor in
            await AppBootManager.shared.promptForPairing(on: self)
            NotificationCenter.default.post(name: .mukaHomeNeedsRefresh, object: nil)
        }
    }

    func mukaSignIn()
    {
        Task { @MainActor in
            do
            {
                try await AuthManager.shared.signIn(presentingViewController: self)
            }
            catch is CancellationError
            {
                // Sign-in screen was closed.
            }
            catch
            {
                ToastView(error: error).show(in: self)
            }

            NotificationCenter.default.post(name: .mukaHomeNeedsRefresh, object: nil)
        }
    }
}

private extension TabBarController
{
    @objc func importApp(_ notification: Notification)
    {
        // mukaIPA: when mukaIPA is opened with a shared .ipa, this can arrive before the database has started.
        // Don't load the tabs that early (they would fetch empty lists); switch once the tabs are loaded.
        guard self.isViewLoaded else {
            self.mukaPendingTabIndex = Tab.myApps.rawValue
            return
        }
        self.selectedIndex = Tab.myApps.rawValue
    }

    @objc func openErrorLog(_ notification: Notification)
    {
        self.selectedIndex = Tab.settings.rawValue
    }
}
