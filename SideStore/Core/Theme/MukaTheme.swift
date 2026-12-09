//
//  MukaTheme.swift
//  mukaIPA
//
//  Brand colors and the animated "digital" red/black background used across the app:
//  a slowly shifting red/black gradient, a faint grid, falling columns of red digits
//  and a scanline sweeping down the screen. Everything runs on Core Animation (no per-frame CPU work).
//

import UIKit
import SwiftUI

public enum MukaTheme
{
    /// Brand red used for tint and accents (matches the app icon).
    public static let red = UIColor(red: 227.0 / 255.0, green: 18.0 / 255.0, blue: 31.0 / 255.0, alpha: 1.0)
    public static let deepRed = UIColor(red: 110.0 / 255.0, green: 0.0, blue: 8.0 / 255.0, alpha: 1.0)
    public static let darkRed = UIColor(red: 42.0 / 255.0, green: 0.0, blue: 4.0 / 255.0, alpha: 1.0)
    public static let black = UIColor(red: 5.0 / 255.0, green: 0.0, blue: 1.0 / 255.0, alpha: 1.0)

    /// SwiftUI versions of the brand colors.
    public static let redColor = Color(red: 227.0 / 255.0, green: 18.0 / 255.0, blue: 31.0 / 255.0)
    public static let deepRedColor = Color(red: 110.0 / 255.0, green: 0.0, blue: 8.0 / 255.0)
    public static let okColor = Color(red: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0)
    public static let warnColor = Color(red: 255.0 / 255.0, green: 159.0 / 255.0, blue: 10.0 / 255.0)

    /// Global UIKit styling (tab bar, switches, progress bars) in brand colors.
    @MainActor
    public static func applyAppearance()
    {
        UITabBar.appearance().tintColor = MukaTheme.red
        UITabBar.appearance().unselectedItemTintColor = UIColor.white.withAlphaComponent(0.6)
        UISwitch.appearance().onTintColor = MukaTheme.red
        UIProgressView.appearance().progressTintColor = MukaTheme.red
        UIPageControl.appearance().currentPageIndicatorTintColor = MukaTheme.red
        UIRefreshControl.appearance().tintColor = UIColor.white
    }
}

/// Dark glass card with a thin red edge, used by mukaIPA's SwiftUI screens.
public struct MukaCard: ViewModifier
{
    var cornerRadius: CGFloat = 20

    public func body(content: Content) -> some View
    {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: self.cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(0.5))
            )
            .overlay(
                RoundedRectangle(cornerRadius: self.cornerRadius, style: .continuous)
                    .stroke(MukaTheme.redColor.opacity(0.35), lineWidth: 1)
            )
    }
}

public extension View
{
    func mukaCard(cornerRadius: CGFloat = 20) -> some View
    {
        self.modifier(MukaCard(cornerRadius: cornerRadius))
    }
}

public extension Text
{
    /// Small red monospaced section caption, e.g. "СТАТУС".
    func mukaCaption() -> Text
    {
        self
            .font(.system(size: 12, weight: .heavy, design: .monospaced))
            .foregroundColor(MukaTheme.redColor)
            .kerning(1.5)
    }
}

/// Background designs the user can pick in Settings → Персонализация → ФОН.
public enum MukaBackgroundStyle: String, CaseIterable, Identifiable
{
    case matrix     // gradient + grid + falling digits + scanline (default)
    case circuit    // gradient + bright grid + scanline
    case sparks     // gradient + rising red sparks
    case calm       // slowly shifting gradient only
    case dark       // static, no animation (saves battery)

    public var id: String { self.rawValue }

    public var title: String {
        switch self
        {
        case .matrix: return "Цифровой дождь"
        case .circuit: return "Схема"
        case .sparks: return "Искры"
        case .calm: return "Плавный градиент"
        case .dark: return "Тёмный без анимации"
        }
    }

    public var subtitle: String {
        switch self
        {
        case .matrix: return "Падающие цифры, сетка и сканер"
        case .circuit: return "Яркая сетка и бегущая линия"
        case .sparks: return "Красные искры поднимаются вверх"
        case .calm: return "Только переливающийся фон"
        case .dark: return "Экономит заряд"
        }
    }

    public var icon: String {
        switch self
        {
        case .matrix: return "number"
        case .circuit: return "square.grid.3x3"
        case .sparks: return "sparkles"
        case .calm: return "drop.fill"
        case .dark: return "moon.fill"
        }
    }

    private static let key = "mukaIPA.backgroundStyle"
    public static let didChangeNotification = Notification.Name("mukaIPA.backgroundStyleDidChange")

    public static var current: MukaBackgroundStyle {
        get { MukaBackgroundStyle(rawValue: UserDefaults.standard.string(forKey: self.key) ?? "") ?? .matrix }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: self.key)
            NotificationCenter.default.post(name: self.didChangeNotification, object: nil)
        }
    }
}

/// Settings section to pick the background design.
public struct MukaBackgroundStylePicker: View
{
    @State private var selected = MukaBackgroundStyle.current

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ФОН")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color.white.opacity(0.6))
                .padding(.horizontal, 16)

            VStack(spacing: 0) {
                ForEach(Array(MukaBackgroundStyle.allCases.enumerated()), id: \.element.id) { index, style in
                    if index > 0
                    {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(height: 0.5)
                            .padding(.horizontal, 16)
                    }

                    SwiftUI.Button {
                        self.selected = style
                        MukaBackgroundStyle.current = style
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: style.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(MukaTheme.redColor)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(style.title)
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(.white)
                                Text(style.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.white.opacity(0.6))
                            }
                            Spacer()
                            if self.selected == style
                            {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(MukaTheme.redColor)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(minHeight: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(Color.black.opacity(0.45))
            .cornerRadius(14)
        }
    }
}

/// Full-size animated background. Put it behind transparent content (see `TabBarController`).
/// Respects "Reduce Motion": everything is shown static in that case.
public final class MukaAnimatedBackgroundView: UIView
{
    public override class var layerClass: AnyClass { CAGradientLayer.self }

    private var gradientLayer: CAGradientLayer { self.layer as! CAGradientLayer }
    private let gridLayer = CAShapeLayer()
    private let rainLayer = CALayer()
    private let scanlineLayer = CAGradientLayer()
    private let sparksLayer = CAEmitterLayer()
    private var columns: [CATextLayer] = []
    private var builtForSize: CGSize = .zero
    private var glyphTimer: Timer?

    private static let glyphs: [Character] = Array("0123456789ABCDEF01010110")
    private static let columnSpacing: CGFloat = 22
    private static let lineHeight: CGFloat = 15
    private static let gridSpacing: CGFloat = 28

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

    deinit
    {
        self.glyphTimer?.invalidate()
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

        // Faint red grid ("circuit board").
        self.gridLayer.strokeColor = MukaTheme.red.withAlphaComponent(0.07).cgColor
        self.gridLayer.fillColor = nil
        self.gridLayer.lineWidth = 0.5
        self.layer.addSublayer(self.gridLayer)

        self.rainLayer.masksToBounds = true
        self.layer.addSublayer(self.rainLayer)

        // Horizontal scanline that sweeps from top to bottom.
        self.scanlineLayer.colors = [
            MukaTheme.red.withAlphaComponent(0.0).cgColor,
            MukaTheme.red.withAlphaComponent(0.22).cgColor,
            UIColor.white.withAlphaComponent(0.10).cgColor,
            MukaTheme.red.withAlphaComponent(0.0).cgColor,
        ]
        self.scanlineLayer.locations = [0.0, 0.7, 0.78, 1.0]
        self.scanlineLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        self.scanlineLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        self.layer.addSublayer(self.scanlineLayer)

        // Rising red sparks (only for the "sparks" style).
        self.sparksLayer.emitterShape = .line
        self.sparksLayer.renderMode = .additive
        self.sparksLayer.emitterCells = [Self.makeSparkCell()]
        self.sparksLayer.birthRate = 0
        self.layer.addSublayer(self.sparksLayer)

        NotificationCenter.default.addObserver(self, selector: #selector(MukaAnimatedBackgroundView.restartAnimations),
                                               name: MukaBackgroundStyle.didChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(MukaAnimatedBackgroundView.restartAnimations),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(MukaAnimatedBackgroundView.restartAnimations),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    private static func makeSparkCell() -> CAEmitterCell
    {
        let size = CGSize(width: 16, height: 16)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [MukaTheme.red.cgColor, MukaTheme.red.withAlphaComponent(0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])
            {
                context.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 8, y: 8), startRadius: 0,
                                                     endCenter: CGPoint(x: 8, y: 8), endRadius: 8, options: [])
            }
        }

        let cell = CAEmitterCell()
        cell.contents = image.cgImage
        cell.birthRate = 7
        cell.lifetime = 12
        cell.lifetimeRange = 4
        cell.velocity = 45
        cell.velocityRange = 25
        cell.emissionLongitude = -.pi / 2
        cell.emissionRange = .pi / 10
        cell.scale = 0.45
        cell.scaleRange = 0.3
        cell.alphaSpeed = -0.07
        cell.xAcceleration = 3
        return cell
    }

    /// Shows only the layers the chosen background style uses.
    private func applyStyleLayers(_ style: MukaBackgroundStyle, reduceMotion: Bool)
    {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.gridLayer.isHidden = !(style == .matrix || style == .circuit)
        self.gridLayer.strokeColor = MukaTheme.red.withAlphaComponent(style == .circuit ? 0.16 : 0.07).cgColor
        self.rainLayer.isHidden = style != .matrix
        self.scanlineLayer.isHidden = reduceMotion || !(style == .matrix || style == .circuit)
        self.sparksLayer.isHidden = style != .sparks
        self.sparksLayer.birthRate = (style == .sparks && !reduceMotion) ? 1 : 0
        self.sparksLayer.emitterPosition = CGPoint(x: self.bounds.midX, y: self.bounds.maxY + 10)
        self.sparksLayer.emitterSize = CGSize(width: self.bounds.width, height: 1)
        if style == .dark
        {
            self.gradientLayer.colors = [MukaTheme.black.cgColor, MukaTheme.black.cgColor, MukaTheme.darkRed.cgColor, MukaTheme.black.cgColor]
        }
        else
        {
            self.gradientLayer.colors = self.paletteA
        }
        CATransaction.commit()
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

        guard self.bounds.width > 0, self.bounds.height > 0, self.bounds.size != self.builtForSize else { return }
        self.builtForSize = self.bounds.size

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.gridLayer.frame = self.bounds
        self.gridLayer.path = self.makeGridPath(in: self.bounds)
        self.rainLayer.frame = self.bounds
        self.scanlineLayer.frame = CGRect(x: 0, y: 0, width: self.bounds.width, height: 140)
        self.buildColumns()
        CATransaction.commit()

        self.restartAnimations()
    }

    public override func didMoveToWindow()
    {
        super.didMoveToWindow()
        self.restartAnimations()
    }

    private func makeGridPath(in rect: CGRect) -> CGPath
    {
        let path = UIBezierPath()
        var x: CGFloat = 0
        while x <= rect.width
        {
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: rect.height))
            x += Self.gridSpacing
        }
        var y: CGFloat = 0
        while y <= rect.height
        {
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: rect.width, y: y))
            y += Self.gridSpacing
        }
        return path.cgPath
    }

    private static func randomColumnText(count: Int) -> String
    {
        (0..<count).map { _ in String(Self.glyphs.randomElement()!) }.joined(separator: "\n")
    }

    private func buildColumns()
    {
        self.columns.forEach { $0.removeFromSuperlayer() }
        self.columns.removeAll()

        let count = Int(self.bounds.width / Self.columnSpacing) + 1
        let font = UIFont.monospacedSystemFont(ofSize: 13, weight: .bold)
        let scale = self.window?.screen.scale ?? UIScreen.main.scale

        for index in 0..<count
        {
            let glyphCount = Int.random(in: 8...22)
            let height = CGFloat(glyphCount) * Self.lineHeight

            let column = CATextLayer()
            column.contentsScale = scale
            column.font = font
            column.fontSize = 13
            column.alignmentMode = .center
            column.foregroundColor = MukaTheme.red.cgColor
            column.string = Self.randomColumnText(count: glyphCount)
            column.frame = CGRect(x: CGFloat(index) * Self.columnSpacing, y: -height, width: Self.columnSpacing, height: height)
            column.opacity = Float.random(in: 0.18...0.45)

            // Trail fades out towards the top; the bottom (the "head") is brightest.
            let fade = CAGradientLayer()
            fade.frame = column.bounds
            fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor]
            fade.locations = [0.0, 0.9]
            column.mask = fade

            self.rainLayer.addSublayer(column)
            self.columns.append(column)
        }
    }

    @objc private func restartAnimations()
    {
        self.gradientLayer.removeAnimation(forKey: "muka.gradient")
        self.scanlineLayer.removeAnimation(forKey: "muka.scan")
        self.columns.forEach { $0.removeAnimation(forKey: "muka.fall") }
        self.glyphTimer?.invalidate()
        self.glyphTimer = nil

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let style = MukaBackgroundStyle.current
        self.applyStyleLayers(style, reduceMotion: reduceMotion)

        guard self.window != nil, self.bounds.height > 0 else { return }

        // Static styles: nothing to animate.
        if style == .dark { return }

        if reduceMotion
        {
            // Static "frozen" rain at random heights.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for column in self.columns
            {
                column.position.y = CGFloat.random(in: 0...self.bounds.height)
            }
            CATransaction.commit()
            return
        }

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
        self.gradientLayer.add(group, forKey: "muka.gradient")

        let scan = CABasicAnimation(keyPath: "position.y")
        scan.fromValue = -70
        scan.toValue = self.bounds.height + 70
        scan.duration = 4.5
        scan.repeatCount = .infinity
        scan.isRemovedOnCompletion = false
        self.scanlineLayer.add(scan, forKey: "muka.scan")

        let now = CACurrentMediaTime()
        for column in self.columns
        {
            let height = column.bounds.height
            let fall = CABasicAnimation(keyPath: "position.y")
            fall.fromValue = -height / 2
            fall.toValue = self.bounds.height + height / 2
            fall.duration = Double.random(in: 5.0...12.0)
            fall.beginTime = now - Double.random(in: 0...fall.duration) // start mid-fall so the screen is never empty
            fall.repeatCount = .infinity
            fall.isRemovedOnCompletion = false
            column.add(fall, forKey: "muka.fall")
        }

        // Every so often, a few columns "recompute" their digits.
        self.glyphTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            guard let self = self, !self.columns.isEmpty else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for _ in 0..<2
            {
                let column = self.columns.randomElement()!
                let count = Int(column.bounds.height / Self.lineHeight)
                column.string = Self.randomColumnText(count: count)
            }
            CATransaction.commit()
        }
    }

    public override func willMove(toWindow newWindow: UIWindow?)
    {
        super.willMove(toWindow: newWindow)
        if newWindow == nil
        {
            self.glyphTimer?.invalidate()
            self.glyphTimer = nil
        }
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
    /// Makes a tab's list transparent so the shared animated background
    /// (installed once behind all tabs in `TabBarController`) shows through.
    func applyMukaBackground()
    {
        self.backgroundColor = .clear
        if let tableView = self as? UITableView
        {
            tableView.backgroundView = nil
        }
    }
}
