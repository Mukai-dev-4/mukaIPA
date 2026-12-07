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
        case news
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

        #if !os(tvOS)
        self.addCuteMomentButton()
        #endif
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

        #if targetEnvironment(simulator)
        // mukaIPA preview screenshots (CI only): open the cute mmnt window.
        if UserDefaults.standard.bool(forKey: "mukaPreviewCute")
        {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.presentCuteMoment() }
        }
        #endif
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

#if !os(tvOS)
private extension TabBarController
{
    /// mukaIPA: floating "cute mmnt" pill above the tab bar.
    func addCuteMomentButton()
    {
        var configuration = UIButton.Configuration.filled()
        configuration.title = "cute mmnt"
        configuration.image = UIImage(systemName: "sparkles")
        configuration.imagePadding = 6
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = MukaTheme.red
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 16)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.monospacedSystemFont(ofSize: 14, weight: .heavy)
            return attributes
        }

        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in
            self?.presentCuteMoment()
        })
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityIdentifier = "cuteMomentButton"
        button.layer.shadowColor = MukaTheme.red.cgColor
        button.layer.shadowOpacity = 0.6
        button.layer.shadowRadius = 10
        button.layer.shadowOffset = .zero
        self.view.addSubview(button)

        NSLayoutConstraint.activate([
            button.trailingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            button.bottomAnchor.constraint(equalTo: self.tabBar.topAnchor, constant: -12),
        ])
    }
}
#endif

extension TabBarController
{
    @objc func presentCuteMoment()
    {
        #if !os(tvOS)
        guard self.presentedViewController == nil else { return }

        let hostingController = UIHostingController(rootView: CuteMomentView())
        hostingController.modalPresentationStyle = .pageSheet
        if let sheet = hostingController.sheetPresentationController
        {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
            sheet.preferredCornerRadius = 28
        }
        self.present(hostingController, animated: true)
        #endif
    }
}

private extension TabBarController
{
    @objc func importApp(_ notification: Notification)
    {
        self.selectedIndex = Tab.myApps.rawValue
    }

    @objc func openErrorLog(_ notification: Notification)
    {
        self.selectedIndex = Tab.settings.rawValue
    }
}
