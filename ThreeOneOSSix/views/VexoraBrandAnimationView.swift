import SwiftUI
import AVFoundation
import UIKit

/// Silent branded loop. It resumes whenever the app returns to the foreground.
struct VexoraBrandAnimationView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var player = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?

    var body: some View {
        ZStack {
            LoopingVideoLayer(player: player)
                .background(Color(red: 0.12, green: 0.08, blue: 0.19))
                .clipShape(RoundedRectangle(cornerRadius: 18))
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color(red: 0.87, green: 0.81, blue: 0.94), lineWidth: 1)
                .allowsHitTesting(false)
        }
        // One stable aspect ratio across device sizes; keep the full wordmark visible.
        .aspectRatio(900.0 / 420.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .shadow(color: Color.purple.opacity(0.10), radius: 12, y: 4)
        .onAppear {
            preparePlayerIfNeeded()
            if scenePhase == .active { player.play() }
        }
        .onDisappear {
            player.pause()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                preparePlayerIfNeeded()
                player.play()
            } else {
                // iOS suspends ordinary silent video in the background.
                // Pause cleanly and resume automatically on foreground return.
                player.pause()
            }
        }
        .accessibilityLabel("Vexora Pro animated brand video")
    }

    private func preparePlayerIfNeeded() {
        guard looper == nil,
              let url = Bundle.main.url(forResource: "VexoraProLoop", withExtension: "mp4") else { return }
        let item = AVPlayerItem(url: url)
        looper = AVPlayerLooper(player: player, templateItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .advance
    }
}

private struct LoopingVideoLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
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
