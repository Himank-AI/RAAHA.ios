import SwiftUI
import AVKit

struct VideoSplashView: View {
    var manager: LaunchTransitionManager
    @State private var player: AVPlayer?
    @State private var isVideoReady = false
    @State private var hasFinishedPlaying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                staticImageFallback
            } else if let player, isVideoReady {
                VideoPlayerView(player: player)
                    .ignoresSafeArea()
                    .background(Theme.background)
                    .onAppear {
                        player.play()
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { _ in
                        handleVideoFinished()
                    }
                    .onChange(of: hasFinishedPlaying) { _, finished in
                        if finished {
                            manager.finish(animated: true)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("RAAHA splash screen")
                    .accessibilityAction(named: Text("Skip")) {
                        handleVideoFinished()
                    }
            } else {
                staticImageFallback
            }
        }
        .onAppear {
            setupVideo()
            manager.start(reduceMotion: reduceMotion)
        }
        .onDisappear {
            player?.pause()
        }
    }

    private var staticImageFallback: some View {
        Image("RAAHALogo")
            .resizable()
            .scaledToFit()
            .frame(width: 120, height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .background(Theme.background)
            .ignoresSafeArea()
            .onAppear {
                if reduceMotion {
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(800))
                        manager.finish(animated: true)
                    }
                }
            }
    }

    private func setupVideo() {
        guard let url = Bundle.main.url(forResource: "SplashVideo", withExtension: "mp4") else {
            print("SplashVideo.mp4 not found in bundle")
            return
        }

        let asset = AVAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.isMuted = true
        newPlayer.actionAtItemEnd = .none

        player = newPlayer

        Task {
            do {
                let _ = try await asset.load(.isPlayable)
                await MainActor.run {
                    isVideoReady = true
                }
            } catch {
                print("Failed to load video: \(error)")
            }
        }
    }

    private func handleVideoFinished() {
        guard !hasFinishedPlaying else { return }
        hasFinishedPlaying = true
        player?.pause()
    }
}

private struct VideoPlayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> UIView {
        let view = PlayerUIView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = UIColor(Theme.background)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let playerView = uiView as? PlayerUIView {
            playerView.playerLayer.player = player
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        if let playerView = uiView as? PlayerUIView {
            playerView.playerLayer.player = nil
        }
    }
}

private class PlayerUIView: UIView {
    var playerLayer: AVPlayerLayer {
        return layer as! AVPlayerLayer
    }

    override class var layerClass: AnyClass {
        return AVPlayerLayer.self
    }
}

#Preview {
    VideoSplashView(manager: LaunchTransitionManager())
}