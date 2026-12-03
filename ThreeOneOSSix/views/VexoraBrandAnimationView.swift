import SwiftUI
import AVFoundation
import UIKit

/// Owns one looping player and explicitly starts it only after its media is ready.
/// This avoids the silent first-frame freeze that can occur when a queue looper is
/// asked to play before its first item is prepared.
@MainActor
private final class VexoraLoopingPlayback: ObservableObject {
    let player = AVPlayer()

    private let resourceName: String
    private var statusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var configured = false

    init(resourceName: String) {
        self.resourceName = resourceName
        player.isMuted = true
        player.actionAtItemEnd = .pause
    }

    func start() {
        if !configured {
            guard let url = Bundle.main.url(forResource: resourceName, withExtension: "mp4") else {
                return
            }

            let item = AVPlayerItem(url: url)
            player.replaceCurrentItem(with: item)
            configured = true

            statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
                guard observedItem.status == .readyToPlay else { return }
                DispatchQueue.main.async {
                    self?.player.playImmediately(atRate: 1.0)
                }
            }

            endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                self.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { finished in
                    guard finished else { return }
                    self.player.playImmediately(atRate: 1.0)
                }
            }
        } else {
            resume()
        }
    }

    func resume() {
        guard configured, player.currentItem?.status == .readyToPlay else { return }
        if player.currentTime() >= (player.currentItem?.duration ?? .zero) {
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.playImmediately(atRate: 1.0)
    }

    func pause() {
        player.pause()
    }

    deinit {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
    }
}

/// Silent looping hero animation on the Features screen.
struct VexoraBrandAnimationView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var playback = VexoraLoopingPlayback(resourceName: "VexoraProLoop")

    var body: some View {
        ZStack {
            LoopingVideoLayer(player: playback.player)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.purple.opacity(0.72), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .shadow(color: .purple.opacity(0.18), radius: 14, y: 4)
        .onAppear { playback.start() }
        // Keep the Features hero alive while a section is pushed on top of it.
        .onChange(of: scenePhase) { phase in
            if phase == .active { playback.resume() }
        }
        .accessibilityLabel("Vexora Pro cyber cat animation")
    }
}

/// Looping animation shown above the patch controls on every Project section detail page.
struct VexoraSectionAnimationView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var playback = VexoraLoopingPlayback(resourceName: "VexoraSectionLoop")

    var body: some View {
        ZStack {
            LoopingVideoLayer(player: playback.player)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.purple.opacity(0.68), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .shadow(color: .purple.opacity(0.16), radius: 12, y: 3)
        .onAppear { playback.start() }
        .onDisappear { playback.pause() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { playback.resume() }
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
        view.playerLayer.backgroundColor = UIColor.black.cgColor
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
