import SwiftUI
import AVFoundation
import UIKit

/// Branded, silent looping video with a restrained animated wordmark.
struct VexoraBrandAnimationView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var player = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?
    @State private var visibleLetters = 0
    private let brand = Array("Vexora Pro")

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LoopingVideoLayer(player: player)
                .background(Color(red: 0.035, green: 0.055, blue: 0.085))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.42)],
                startPoint: .center,
                endPoint: .bottom
            )
            HStack(spacing: 0) {
                ForEach(Array(brand.enumerated()), id: \.offset) { index, letter in
                    Text(String(letter))
                        .opacity(index < visibleLetters ? 1 : 0.12)
                        .foregroundStyle(Color(red: 0.82, green: 0.90, blue: 0.98))
                }
            }
            .font(.system(size: 23, weight: .semibold, design: .rounded))
            .tracking(0.6)
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(red: 0.50, green: 0.70, blue: 0.88).opacity(0.28), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .aspectRatio(900.0 / 420.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { startPlayback() }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                startPlayback()
            } else {
                player.pause()
            }
        }
        .onDisappear { player.pause() }
        .accessibilityLabel("Vexora Pro animated brand video")
    }

    private func startPlayback() {
        if looper == nil,
           let url = Bundle.main.url(forResource: "VexoraProLoop", withExtension: "mp4") {
            let item = AVPlayerItem(url: url)
            looper = AVPlayerLooper(player: player, templateItem: item)
            player.isMuted = true
        }
        player.play()
        visibleLetters = 0
        Task { @MainActor in
            for index in 1...brand.count {
                try? await Task.sleep(nanoseconds: 95_000_000)
                withAnimation(.easeOut(duration: 0.18)) {
                    visibleLetters = index
                }
            }
        }
    }
}

private struct LoopingVideoLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.playerLayer.player = player
    }
}

private final class PlayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
