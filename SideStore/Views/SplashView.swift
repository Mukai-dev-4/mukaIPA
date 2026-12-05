//
//  SplashView.swift
//  SideStore
//
//  Created by Magesh K on 14/8/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import SwiftUI

@MainActor
final class SplashViewModel: ObservableObject {
    @Published var status: String = ""

    func updateStatus(_ text: String) {
        status = text
    }
}

struct SplashView: View {
    @ObservedObject var viewModel: SplashViewModel
    @State private var isBreathing = false

    var body: some View {
        ZStack {
            // mukaIPA animated red/black background
            MukaAnimatedBackground()
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer()

                Image(uiImage: UIImage(named: "AppIcon") ?? UIImage(named: "AppIcon60x60") ?? UIImage(systemName: "app.fill")!)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 104, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: Color(uiColor: MukaTheme.red).opacity(0.55), radius: 18, x: 0, y: 6)
                    .scaleEffect(isBreathing ? 1.05 : 1.0)
                    .animation(
                        .easeInOut(duration: 1.8).repeatForever(autoreverses: true),
                        value: isBreathing
                    )
                    .onAppear {
                        isBreathing = true
                    }

                // "muka" in brand red, "IPA" in white
                HStack(spacing: 0) {
                    Text("muka").foregroundColor(Color(uiColor: MukaTheme.red))
                    Text("IPA").foregroundColor(.white)
                }
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .shadow(color: .black.opacity(0.6), radius: 4, x: 0, y: 2)

                Spacer()

                if !viewModel.status.isEmpty {
                    Text(viewModel.status)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .transition(.opacity)
                }
            }
            .padding(.bottom, 48)
        }
        .preferredColorScheme(.dark)
    }
}
