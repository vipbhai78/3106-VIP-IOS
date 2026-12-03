import SwiftUI
import AVFoundation
import UIKit

/// Silent looping hero animation on the Features screen.
struct VexoraBrandAnimationView: View {
    @State private var player = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?

    var body: some View {
        ZStack {
            LoopingVideoLayer(player: player)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.purple.opacity(0.72), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: 360)
        .shadow(color: .purple.opacity(0.18), radius: 14, y: 4)
        .onAppear {
            guard looper == nil,
                  let url = Bundle.main.url(forResource: "VexoraProLoop", withExtension: "mp4") else { return }
            let item = AVPlayerItem(url: url)
            looper = AVPlayerLooper(player: player, templateItem: item)
            player.isMuted = true
            player.play()
        }
        // Do not pause on navigation push: the hero animation keeps running
        // while a Project section is opened from the same Features stack.
        .accessibilityLabel("Vexora Pro cyber cat animation")
    }
}

/// Looping animation shown at the top of every Project section detail page.
struct VexoraSectionAnimationView: View {
    @State private var player = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?

    var body: some View {
        ZStack {
            LoopingVideoLayer(player: player)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.purple.opacity(0.68), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .shadow(color: .purple.opacity(0.16), radius: 12, y: 3)
        .onAppear {
            guard looper == nil,
                  let url = Bundle.main.url(forResource: "VexoraSectionLoop", withExtension: "mp4") else { return }
            let item = AVPlayerItem(url: url)
            looper = AVPlayerLooper(player: player, templateItem: item)
            player.isMuted = true
            player.play()
        }
        .accessibilityLabel("Vexora Pro patch activation cat animation")
    }
}

private struct LoopingVideoLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        // Fit the complete frame. Never crop or zoom the generated artwork.
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.playerLayer.player = player
        uiView.playerLayer.videoGravity = .resizeAspect
    }
}

private final class PlayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
