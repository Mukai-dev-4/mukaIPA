//
//  MukaLocalizer.swift
//  mukaIPA
//
//  Russian is the app's default language (ru.lproj/Localizable.strings, CFBundleDevelopmentRegion = ru).
//  Texts written in code use NSLocalizedString / SwiftUI Text and are translated automatically.
//  Texts baked into storyboards are translated at runtime with these helpers.
//

import UIKit

enum MukaLocalizer
{
    /// Translation for an English UI string, or the string itself if there is none.
    static func tr(_ text: String) -> String
    {
        Bundle.main.localizedString(forKey: text, value: text, table: nil)
    }

    /// Translates labels, buttons and text field placeholders in a view hierarchy.
    static func localize(_ view: UIView)
    {
        if let label = view as? UILabel, let text = label.text, !text.isEmpty
        {
            let translated = tr(text)
            if translated != text { label.text = translated }
        }
        else if let button = view as? UIButton
        {
            if let title = button.title(for: .normal), !title.isEmpty
            {
                let translated = tr(title)
                if translated != title { button.setTitle(translated, for: .normal) }
            }
        }
        else if let textField = view as? UITextField, let placeholder = textField.placeholder
        {
            let translated = tr(placeholder)
            if translated != placeholder { textField.placeholder = translated }
        }

        for subview in view.subviews
        {
            localize(subview)
        }
    }

    /// Translates tab bar item titles and the root navigation titles of every tab.
    static func localizeTabs(of tabBarController: UITabBarController)
    {
        for viewController in tabBarController.viewControllers ?? []
        {
            if let title = viewController.tabBarItem.title
            {
                viewController.tabBarItem.title = tr(title)
            }

            let root = (viewController as? UINavigationController)?.viewControllers.first ?? viewController
            if let title = root.navigationItem.title
            {
                root.navigationItem.title = tr(title)
            }
            else if let title = root.title
            {
                root.title = tr(title)
            }
        }
    }
}
