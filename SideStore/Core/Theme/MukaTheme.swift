//
//  MukaTheme.swift
//  mukaIPA
//
//  Brand colors and the animated red/black background used across the app.
//

import UIKit
import SwiftUI

public enum MukaTheme
{
    /// Brand red used for tint and accents (matches the app icon).
    public static let red = UIColor(red: 227.0 / 255.0, green: 18.0 / 255.0, blue: 31.0 / 255.0, alpha: 1.0)
    public static let deepRed = UIColor(red: 120.0 / 255.0, green: 0.0, blue: 8.0 / 255.0, alpha: 1.0)
    public static let darkRed = UIColor(red: 52.0 / 255.0, green: 0.0, blue: 4.0 / 255.0, alpha: 1.0)
    public static let black = UIColor(red: 6.0 / 255.0, green: 0.0, blue: 1.0 / 255.0, alpha: 1.0)
}

/// A full-size view that slowly shifts a red/black gradient and sweeps a soft white sheen across it.
/// Safe to use as a `UICollectionView.backgroundView` / `UITableView.backgroundView`; subviews render on top.
/// Respects "Reduce Motion": the gradient is shown static in that case.
public final class MukaAnimatedBackgroundView: UIView
{
    public override class var layerClass: AnyClass { CAGradientLayer.self }

    private var gradientLayer: CAGradientLayer { self.layer as! CAGradientLayer }
    private let sheenLayer = CAGradientLayer()

    private static let gradientAnimationKey = "muka.gradient"
    private static let sheenAnimationKey = "muka.sheen"

    public override init(frame: CGRect)
    {
        super.init(frame: frame)
        self.configure()
    }

    public required init?(coder: NSCoder)
    {
        super.init(coder: coder)
        self.configure()
    }

    private func configure()
    {
        self.isUserInteractionEnabled = false
        self.backgroundColor = MukaTheme.black
        self.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        self.gradientLayer.colors = self.paletteA
        self.gradientLayer.locations = [0.0, 0.45, 0.75, 1.0]
        self.gradientLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.gradientLayer.endPoint = CGPoint(x: 1.0, y: 1.0)

        // Soft diagonal white sheen ("перелив").
        self.sheenLayer.colors = [
            UIColor.white.withAlphaComponent(0.0).cgColor,
            UIColor.white.withAlphaComponent(0.10).cgColor,
            UIColor.white.withAlphaComponent(0.0).cgColor,
        ]
        self.sheenLayer.locations = [0.0, 0.5, 1.0]
        self.sheenLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.sheenLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.layer.insertSublayer(self.sheenLayer, at: 0)

        NotificationCenter.default.addObserver(self, selector: #selector(MukaAnimatedBackgroundView.restartAnimations),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(MukaAnimatedBackgroundView.restartAnimations),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    private var paletteA: [CGColor] {
        [MukaTheme.darkRed.cgColor, MukaTheme.black.cgColor, MukaTheme.deepRed.cgColor, MukaTheme.black.cgColor]
    }

    private var paletteB: [CGColor] {
        [MukaTheme.black.cgColor, MukaTheme.deepRed.cgColor, MukaTheme.black.cgColor, MukaTheme.darkRed.cgColor]
    }

    public override func layoutSubviews()
    {
        super.layoutSubviews()

        // Sheen band is wider than the view so it can travel fully across it.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let side = max(self.bounds.width, self.bounds.height) * 1.6
        self.sheenLayer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        self.sheenLayer.position = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        CATransaction.commit()
    }

    public override func didMoveToWindow()
    {
        super.didMoveToWindow()
        self.restartAnimations()
    }

    @objc private func restartAnimations()
    {
        self.gradientLayer.removeAnimation(forKey: Self.gradientAnimationKey)
        self.sheenLayer.removeAnimation(forKey: Self.sheenAnimationKey)

        guard self.window != nil, !UIAccessibility.isReduceMotionEnabled else {
            self.sheenLayer.isHidden = UIAccessibility.isReduceMotionEnabled
            return
        }
        self.sheenLayer.isHidden = false

        let colors = CABasicAnimation(keyPath: "colors")
        colors.fromValue = self.paletteA
        colors.toValue = self.paletteB

        let start = CABasicAnimation(keyPath: "startPoint")
        start.fromValue = CGPoint(x: 0.0, y: 0.0)
        start.toValue = CGPoint(x: 1.0, y: 0.0)
        let end = CABasicAnimation(keyPath: "endPoint")
        end.fromValue = CGPoint(x: 1.0, y: 1.0)
        end.toValue = CGPoint(x: 0.0, y: 1.0)

        let group = CAAnimationGroup()
        group.animations = [colors, start, end]
        group.duration = 9.0
        group.autoreverses = true
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        group.isRemovedOnCompletion = false
        self.gradientLayer.add(group, forKey: Self.gradientAnimationKey)

        let travel = max(self.bounds.width, self.bounds.height) * 1.6
        let sweep = CABasicAnimation(keyPath: "transform.translation.x")
        sweep.fromValue = -travel
        sweep.toValue = travel
        sweep.duration = 6.0
        sweep.repeatCount = .infinity
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sweep.isRemovedOnCompletion = false
        self.sheenLayer.add(sweep, forKey: Self.sheenAnimationKey)
    }
}

/// SwiftUI wrapper around `MukaAnimatedBackgroundView`.
public struct MukaAnimatedBackground: UIViewRepresentable
{
    public init() {}

    public func makeUIView(context: Context) -> MukaAnimatedBackgroundView
    {
        MukaAnimatedBackgroundView(frame: .zero)
    }

    public func updateUIView(_ uiView: MukaAnimatedBackgroundView, context: Context) {}
}

public extension UIScrollView
{
    /// Puts the animated mukaIPA background behind a collection or table view's content.
    func applyMukaBackground()
    {
        let background = MukaAnimatedBackgroundView(frame: self.bounds)
        if let collectionView = self as? UICollectionView
        {
            collectionView.backgroundView = background
        }
        else if let tableView = self as? UITableView
        {
            tableView.backgroundView = background
        }
    }
}
