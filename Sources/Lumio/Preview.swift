import SwiftUI
import AVFoundation

// Aperçu au survol d'une carte : après un court instant, la vidéo joue quelques secondes dans la
// vignette, sans le son. Un seul aperçu à la fois, arrêté dès que le pointeur s'en va.

@MainActor
final class HoverPreview: ObservableObject {
    static let shared = HoverPreview()

    /// Carte dont l'aperçu est demandé (en préparation ou en lecture).
    @Published private(set) var activeKey: UUID?
    /// Vrai une fois l'image réellement à l'écran.
    @Published private(set) var playing = false
    @Published private(set) var player: AVPlayer?
    /// Sous le pilote de test : la carte de cette vidéo se comporte comme si elle était survolée.
    @Published var forcedVideoID: String?
    private var videoID: String?
    private var task: Task<Void, Never>?
    private weak var state: AppState?

    static var enabled: Bool { UserDefaults.standard.object(forKey: "hoverPreview") as? Bool ?? true }

    /// Réglage de la bande-annonce du bandeau « À la une » de l'accueil.
    static var heroEnabled: Bool { UserDefaults.standard.object(forKey: "heroPreview") as? Bool ?? true }

    /// `hero` : bande-annonce du bandeau d'accueil, plus grande et plus longue qu'un aperçu de carte.
    func start(key: UUID, video: VideoSummary, state: AppState, hero: Bool = false) {
        guard hero ? Self.heroEnabled : Self.enabled, state.playing == nil || state.playerMinimized, activeKey != key else { return }
        stopAll()
        self.state = state
        activeKey = key
        videoID = video.id
        task = Task { [weak self] in
            // Fichier déjà téléchargé : lecture immédiate. Sinon, on demande le flux à YouTube.
            var url: URL?
            if let owned = state.library.item(forVideo: video.id), owned.playable, owned.kind == .video {
                url = owned.mediaURL
            } else if let detail = try? await state.loadDetail(video), let raw = detail.streamURL {
                url = URL(string: raw)
            }
            guard let self, !Task.isCancelled, self.activeKey == key, let url else { return }
            let item = AVPlayerItem(url: url)
            // Petite image, petit débit : l'aperçu tient dans une vignette.
            item.preferredMaximumResolution = hero ? CGSize(width: 1280, height: 720) : CGSize(width: 640, height: 360)
            item.preferredPeakBitRate = hero ? 3_000_000 : 900_000
            let player = AVPlayer(playerItem: item)
            player.isMuted = true
            let total = video.duration ?? 0
            if total > 90 {
                await player.seek(to: CMTime(seconds: min(total * 0.12, 60), preferredTimescale: 600))
            }
            guard !Task.isCancelled, self.activeKey == key else { return }
            self.player = player
            player.play()
            // L'aperçu s'affiche quand la lecture avance vraiment, et s'arrête de lui-même au bout d'un moment.
            let start = player.currentTime().seconds
            var waited = 0.0
            while !Task.isCancelled, self.activeKey == key, waited < (hero ? 60 : 45) {
                try? await Task.sleep(nanoseconds: 150_000_000)
                waited += 0.15
                if !self.playing, player.currentTime().seconds > start + 0.15 { self.playing = true }
                if item.status == .failed { break }
            }
            if !Task.isCancelled, self.activeKey == key { self.stopAll() }
        }
    }

    func stop(key: UUID) {
        guard activeKey == key else { return }
        stopAll()
    }

    func stopAll() {
        task?.cancel()
        task = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        if let videoID { state?.cancelDetail(videoID) }
        videoID = nil
        if playing { playing = false }
        if activeKey != nil { activeKey = nil }
    }
}

/// Calque vidéo de l'aperçu. Il n'existe que le temps du survol : rien ne reste sous le lecteur.
struct PreviewSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView(player: player)
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateNSView(_ view: PlayerLayerView, context: Context) {}
    static func dismantleNSView(_ view: PlayerLayerView, coordinator: ()) { view.playerLayer.player = nil }
}
