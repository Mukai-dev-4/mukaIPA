//
//  MukaComponents.swift
//  mukaIPA
//
//  Reusable SwiftUI pieces for mukaIPA's own screens (onboarding, home):
//  red buttons, glowing hero icons, status rows, numbered instructions
//  and the LocalDevVPN status check.
//

import SwiftUI
import Minimuxer

// MARK: - Buttons

/// Big red gradient button with a soft glow. Turns into dim glass when disabled.
struct MukaPrimaryButtonStyle: ButtonStyle
{
    func makeBody(configuration: Configuration) -> some View
    {
        MukaPrimaryButtonBody(configuration: configuration)
    }
}

private struct MukaPrimaryButtonBody: View
{
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        self.configuration.label
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundColor(Color.white.opacity(self.isEnabled ? 1.0 : 0.45))
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(
                        colors: self.isEnabled ? [MukaTheme.redColor, MukaTheme.deepRedColor] : [Color.white.opacity(0.10), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(self.isEnabled ? 0.22 : 0.08), lineWidth: 1)
            )
            .shadow(color: MukaTheme.redColor.opacity(self.isEnabled ? 0.45 : 0.0), radius: 14, x: 0, y: 6)
            .scaleEffect(self.configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.15), value: self.configuration.isPressed)
    }
}

/// Dark glass button with a red outline.
struct MukaSecondaryButtonStyle: ButtonStyle
{
    func makeBody(configuration: Configuration) -> some View
    {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.14 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(MukaTheme.redColor.opacity(0.55), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Quiet text-only button ("Настроить позже").
struct MukaTextButtonStyle: ButtonStyle
{
    func makeBody(configuration: Configuration) -> some View
    {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundColor(Color.white.opacity(configuration.isPressed ? 0.35 : 0.6))
            .frame(maxWidth: .infinity, minHeight: 36)
            .contentShape(Rectangle())
    }
}

// MARK: - Hero icon

/// Large glowing circle with an SF Symbol (or an image) and a pulsing ring.
struct MukaHeroIcon: View
{
    var systemName: String?
    var image: UIImage?
    var tint: Color
    var size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    init(systemName: String? = nil, image: UIImage? = nil, tint: Color = MukaTheme.redColor, size: CGFloat = 108)
    {
        self.systemName = systemName
        self.image = image
        self.tint = tint
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(self.tint.opacity(0.55), lineWidth: 2)
                .frame(width: self.size, height: self.size)
                .scaleEffect(self.isPulsing ? 1.38 : 1.0)
                .opacity(self.isPulsing ? 0.0 : 0.85)
                .animation(self.reduceMotion ? nil : .easeOut(duration: 2.0).repeatForever(autoreverses: false), value: self.isPulsing)

            Circle()
                .fill(RadialGradient(
                    colors: [self.tint.opacity(0.65), self.tint.opacity(0.14), Color.black.opacity(0.35)],
                    center: .center,
                    startRadius: 2,
                    endRadius: self.size * 0.62
                ))
                .frame(width: self.size, height: self.size)
                .overlay(Circle().stroke(self.tint.opacity(0.75), lineWidth: 1.2))
                .shadow(color: self.tint.opacity(0.6), radius: 22)

            if let image = self.image
            {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: self.size * 0.68, height: self.size * 0.68)
                    .clipShape(RoundedRectangle(cornerRadius: self.size * 0.16, style: .continuous))
            }
            else if let systemName = self.systemName
            {
                Image(systemName: systemName)
                    .font(.system(size: self.size * 0.4, weight: .semibold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: self.size * 1.45, height: self.size * 1.45)
        .accessibilityHidden(true)
        .onAppear {
            guard !self.reduceMotion else { return }
            self.isPulsing = true
        }
    }
}

// MARK: - Rows

enum MukaStatusLevel
{
    case ok
    case warning
    case error
    case neutral

    var color: Color {
        switch self
        {
        case .ok: return MukaTheme.okColor
        case .warning: return MukaTheme.warnColor
        case .error: return MukaTheme.redColor
        case .neutral: return Color.white.opacity(0.6)
        }
    }

    var badge: String {
        switch self
        {
        case .ok: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.circle.fill"
        case .error: return "xmark.circle.fill"
        case .neutral: return "circle.dashed"
        }
    }
}

/// Icon + title + detail + coloured status badge.
struct MukaStatusRow: View
{
    let icon: String
    let title: String
    let detail: String
    let level: MukaStatusLevel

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

            Image(systemName: self.level.badge)
                .font(.system(size: 20))
                .foregroundColor(self.level.color)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "1  Do this" instruction line with a red number bubble.
struct MukaNumberedStep: View
{
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(self.number))
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(MukaTheme.redColor))
            Text(self.text)
                .font(.subheadline)
                .foregroundColor(Color.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Small icon + text line used for tips and limits.
struct MukaInfoLine: View
{
    let icon: String
    let text: String
    var tint: Color = MukaTheme.redColor

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: self.icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(self.tint)
                .frame(width: 22, height: 22)
            Text(self.text)
                .font(.subheadline)
                .foregroundColor(Color.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// Orange warning box for errors shown inline.
struct MukaErrorBanner: View
{
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(MukaTheme.warnColor)
            Text(self.text)
                .font(.footnote)
                .foregroundColor(Color.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MukaTheme.warnColor.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(MukaTheme.warnColor.opacity(0.4), lineWidth: 1)
        )
    }
}

// MARK: - Status checks

enum MukaStatusCheck
{
    static let localDevVPNSchemeURL = URL(string: "localdevvpn://")!
    static let localDevVPNConnectURL = URL(string: "localdevvpn://enable?scheme=sidestore")!
    static let localDevVPNAppStoreURL = URL(string: "https://apps.apple.com/app/localdevvpn/id6755608044")!

    /// Tunnel peer to probe: the manual override from Connection settings, else the discovered peer.
    /// Reads ConnectionConfig, so call it on the main thread.
    static var tunnelPeerIp: String? {
        let overrideIp = ConnectionConfig.shared.overrideTunnelPeerIp.trimmingCharacters(in: .whitespacesAndNewlines)
        return overrideIp.isEmpty ? ConnectionConfig.shared.tunnelPeerIp : overrideIp
    }

    /// True when the LocalDevVPN tunnel is up (or its peer answers within 200 ms).
    /// Can block for up to ~200 ms. Call on the main thread; from background threads use `isVPNConnected(peerIp:)`.
    static func isVPNConnected() -> Bool
    {
        self.isVPNConnected(peerIp: self.tunnelPeerIp)
    }

    /// Thread-safe variant: `peerIp` must be read on the main thread beforehand (see `tunnelPeerIp`).
    static func isVPNConnected(peerIp: String?) -> Bool
    {
        let hasTunnel = Minimuxer.shared.network.activeInterfaces.contains { info in
            info.name.lowercased().hasPrefix("utun") && info.ip.hasPrefix("10.7.")
        }
        if hasTunnel { return true }

        let targetIp = peerIp ?? "10.7.0.1"
        return !targetIp.isEmpty && Minimuxer.shared.core.testDeviceConnection(ifaddr: targetIp, timeout: 200)
    }

    /// Needs "localdevvpn" in LSApplicationQueriesSchemes (Info.plist). Call on the main thread.
    static var isLocalDevVPNInstalled: Bool {
        UIApplication.shared.canOpenURL(Self.localDevVPNSchemeURL)
    }
}
