import SwiftUI
import AVFoundation
import UIKit

/// Full-frame, silently looping Vexora animation for the Features screen.
struct VexoraBrandAnimationView: View {
    private var videoURL: URL? {
        Bundle.main.url(forResource: "VexoraProLoop", withExtension: "mp4")
    }

    var body: some View {
        Group {
            if let videoURL {
                LoopingVideoLayer(url: videoURL)
            } else {
                videoUnavailable
            }
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.purple.opacity(0.76), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .shadow(color: .purple.opacity(0.2), radius: 14, y: 4)
        .accessibilityLabel("Vexora Pro animated cyber cat")
    }

    private var videoUnavailable: some View {
        ZStack {
            Color(red: 0.045, green: 0.02, blue: 0.08)
            Image(systemName: "play.rectangle.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.purple.opacity(0.8))
        }
    }
}

/// Looping animation displayed above the patch controls on every Project page.
struct VexoraSectionAnimationView: View {
    private var videoURL: URL? {
        Bundle.main.url(forResource: "VexoraSectionLoop", withExtension: "mp4")
    }

    var body: some View {
        Group {
            if let videoURL {
                LoopingVideoLayer(url: videoURL)
            } else {
                ZStack {
                    Color(red: 0.045, green: 0.02, blue: 0.08)
                    Image(systemName: "play.rectangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color.purple.opacity(0.8))
                }
            }
        }
        // Match the 16:9 asset so the entire frame remains visible on every
        // iPhone size without zooming or cropping.
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.purple.opacity(0.72), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .shadow(color: .purple.opacity(0.18), radius: 12, y: 3)
        .accessibilityLabel("Vexora Pro patch animation")
    }
}

/// AVPlayerLayer host. Playback starts when the item is ready and loops by
/// seeking the same item to zero, avoiding an AVQueuePlayer/Looper startup race.
private struct LoopingVideoLayer: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.configure(url: url)
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.playerLayer.videoGravity = .resizeAspect
        uiView.configure(url: url)
    }

    static func dismantleUIView(_ uiView: PlayerContainerView, coordinator: ()) {
        uiView.stopPlayback()
    }
}

private final class PlayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    private var currentURL: URL?
    private var player: AVPlayer?
    private var itemStatusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?

    func configure(url: URL) {
        if currentURL == url {
            // SwiftUI may re-render this representable while the view remains
            // mounted. Reassert playback instead of creating another player.
            if player?.timeControlStatus != .playing {
                player?.playImmediately(atRate: 1.0)
            }
            return
        }

        stopPlayback()
        currentURL = url

        let item = AVPlayerItem(url: url)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.isMuted = true
        newPlayer.automaticallyWaitsToMinimizeStalling = true
        player = newPlayer
        playerLayer.player = newPlayer
        playerLayer.videoGravity = .resizeAspect

        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            guard observedItem.status == .readyToPlay else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let player = self.player else { return }
                player.playImmediately(atRate: 1.0)
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            guard let self, let player = self.player else { return }
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { finished in
                if finished {
                    DispatchQueue.main.async {
                        player.playImmediately(atRate: 1.0)
                    }
                }
            }
        }

        // Start immediately as well; the ready callback above retries if the
        // decoder was not ready at the first request.
        newPlayer.playImmediately(atRate: 1.0)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            player?.playImmediately(atRate: 1.0)
        }
    }

    func stopPlayback() {
        player?.pause()
        playerLayer.player = nil
        itemStatusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        player = nil
        currentURL = nil
    }

    deinit {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
    }
}
