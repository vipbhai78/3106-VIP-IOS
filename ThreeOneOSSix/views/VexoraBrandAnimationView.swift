import SwiftUI
import AVFoundation
import UIKit


struct VexoraLoginAnimationView: View {
    private var videoURL: URL? {
        Bundle.main.url(forResource: "VexoraLoginLoop", withExtension: "mp4")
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
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.purple.opacity(0.76), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .shadow(color: .purple.opacity(0.18), radius: 10, y: 3)
        .accessibilityLabel("Vexora Pro login mascot animation")
    }
}

struct VexoraBrandAnimationView: View {
    // New cat animation belongs on the authenticated Patch Projects landing page.
    private var videoURL: URL? {
        Bundle.main.url(forResource: "VexoraLoginLoop", withExtension: "mp4")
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

/// One persistent queue player per mounted video view. AVPlayerLooper repeats
/// the item without an end-notification seek/restart on every loop.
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
    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private var itemStatusObservation: NSKeyValueObservation?

    func configure(url: URL) {
        // Do not recreate or restart the player during ordinary SwiftUI updates.
        guard currentURL != url else { return }

        stopPlayback()
        currentURL = url

        let templateItem = AVPlayerItem(url: url)
        templateItem.preferredForwardBufferDuration = 2.0

        let queue = AVQueuePlayer()
        queue.isMuted = true
        queue.volume = 0
        queue.automaticallyWaitsToMinimizeStalling = true

        let looper = AVPlayerLooper(player: queue, templateItem: templateItem)
        queuePlayer = queue
        playerLooper = looper
        playerLayer.player = queue
        playerLayer.videoGravity = .resizeAspect

        itemStatusObservation = templateItem.observe(\.status, options: [.initial, .new]) { [weak self, weak queue] item, _ in
            guard item.status == .readyToPlay else { return }
            DispatchQueue.main.async {
                guard let self, let queue,
                      self.queuePlayer === queue,
                      queue.timeControlStatus != .playing else { return }
                queue.play()
            }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil,
              let queue = queuePlayer,
              queue.currentItem?.status == .readyToPlay,
              queue.timeControlStatus != .playing else { return }
        queue.play()
    }

    func stopPlayback() {
        itemStatusObservation = nil
        playerLooper?.disableLooping()
        queuePlayer?.pause()
        playerLayer.player = nil
        playerLooper = nil
        queuePlayer = nil
        currentURL = nil
    }

    deinit {
        itemStatusObservation = nil
        playerLooper?.disableLooping()
        queuePlayer?.pause()
    }
}
