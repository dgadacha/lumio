import SwiftUI
import AVKit

// MARK: - Ce que le lecteur sait lire

struct PlayerSubtitle: Identifiable, Hashable {
    let code: String
    let label: String
    /// Fichier .vtt local, ou adresse distante pour une lecture en streaming.
    let url: URL
    /// Vrai pour une transcription ou une traduction générée par YouTube, quel que soit le libellé affiché.
    var automatic = false
    var id: String { url.absoluteString }
}

/// Un fichier de la bibliothèque ou un flux lu sans téléchargement.
struct PlayableMedia: Identifiable, Hashable {
    let id: String
    let video: VideoSummary
    let detailLine: String
    let url: URL
    let kind: MediaKind
    let images: [URL]
    let subtitles: [PlayerSubtitle]
    let startPosition: Double
    let source: Source
    /// Chapitres connus d'avance (flux YouTube) ; pour un fichier, le lecteur les lit dans le fichier.
    var chapters: [Chapter] = []
    /// Planches de vignettes de YouTube, pour l'aperçu au survol de la barre en streaming.
    var storyboard: Storyboard? = nil
    /// Vidéo proposée à la suite, quand celle-ci vient d'une liste.
    var upNext: VideoSummary? = nil
    /// Description de la vidéo, pour l'écran de pause.
    var about: String? = nil
    /// Date de mise en ligne (« 20261026 »).
    var uploadDate: String? = nil
    /// Langue d'origine de la vidéo, pour ne pas démarrer sur un doublage automatique.
    var originalLanguage: String? = nil

    /// D'où vient ce qui est lu : cela décide des menus affichés et de l'endroit où la position est mémorisée.
    enum Source: Hashable {
        /// Téléchargé par Lumio.
        case library(UUID)
        /// Flux YouTube lu sans téléchargement.
        case stream
        /// Film ou épisode trouvé sur le disque ; `path` est le fichier d'origine, jamais la copie temporaire.
        case local(path: String, nextPath: String?)
    }

    var isStream: Bool { source == .stream }
    var localPath: String? {
        if case .local(let path, _) = source { return path }
        return nil
    }
    var nextLocalPath: String? {
        if case .local(_, let next) = source { return next }
        return nil
    }

    init(item: LibraryItem) {
        id = item.id.uuidString
        video = VideoSummary(id: item.videoID, title: item.title, channel: item.channel, duration: item.duration,
                             viewCount: nil, thumbnail: nil)
        about = item.summaryText
        detailLine = [item.channel, item.quality].compactMap { $0 }.joined(separator: " · ")
        url = item.mediaURL
        kind = item.kind
        images = item.images
        subtitles = item.subtitles.map {
            PlayerSubtitle(code: $0.code, label: Fmt.language($0.code), url: item.folderURL.appendingPathComponent($0.file))
        }
        startPosition = item.position
        source = .library(item.id)
    }

    /// Film ou épisode du disque, une fois rendu lisible par `MediaPreparer`.
    init(localPath: String, title: String, detailLine: String, prepared: PreparedMedia, startPosition: Double, nextPath: String?) {
        id = "local-\(LocalTools.fingerprint(localPath))"
        video = VideoSummary(id: id, title: title, channel: nil, duration: prepared.duration > 0 ? prepared.duration : nil,
                             viewCount: nil, thumbnail: nil)
        self.detailLine = detailLine
        url = prepared.playURL
        kind = .video
        images = []
        subtitles = prepared.subtitles
        self.startPosition = startPosition
        source = .local(path: localPath, nextPath: nextPath)
    }

    init(stream detail: VideoDetail, url: URL, startPosition: Double, upNext: VideoSummary? = nil) {
        chapters = detail.chapters
        storyboard = detail.storyboard
        self.upNext = upNext
        about = detail.description
        uploadDate = detail.uploadDate
        originalLanguage = detail.originalLanguage
        let summary = detail.summary
        id = "stream-\(summary.id)"
        video = summary
        detailLine = [summary.channel, L("Streaming")].compactMap { $0 }.joined(separator: " · ")
        self.url = url
        kind = .video
        images = summary.heroImages
        // Pistes manuelles, langue d'origine automatique, puis quelques traductions courantes.
        let common = ["fr", "en", "es", "de", "it", "pt"]
        let originals = detail.autoSubtitles.filter { $0.code.hasSuffix("-orig") }
        let translated = detail.autoSubtitles.filter { common.contains($0.code) }
        // Une ligne par langue : la piste manuelle d'abord, puis la transcription d'origine, puis la traduction.
        var seen = Set<String>()
        subtitles = (detail.subtitles + originals + translated).compactMap { track -> PlayerSubtitle? in
            let language = track.code.replacingOccurrences(of: "-orig", with: "")
            guard let raw = track.url, let remote = URL(string: raw), seen.insert(language).inserted else { return nil }
            let label: String
            if !track.auto { label = track.name }
            else if track.code.hasSuffix("-orig") { label = L("{0} (transcription automatique)", Fmt.language(language)) }
            else { label = L("{0} (traduction automatique)", Fmt.language(language)) }
            return PlayerSubtitle(code: track.code, label: label, url: remote, automatic: track.auto)
        }
        self.startPosition = startPosition
        source = .stream
    }
}

/// Panneaux qui s'ouvrent au-dessus des commandes du lecteur.
enum PlayerPanel: Hashable { case tracks, episodes, speed, quality, ask, comments }

/// Piste audio d'un fichier (version originale, version française…).
struct AudioChoice: Identifiable, Hashable {
    let id: Int
    let label: String
    let language: String?
}

// MARK: - Modèle du lecteur

@MainActor
final class PlayerModel: ObservableObject {
    let media: PlayableMedia
    let player = AVPlayer()

    @Published var time: Double = 0
    @Published var duration: Double = 0
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var caption = ""
    @Published var subtitle: PlayerSubtitle?
    @Published var rate: Float = 1
    @Published var volume: Float = 1 { didSet { player.volume = volume } }
    @Published var maxHeight: Int = 0
    /// Hauteur de l'image réellement affichée (le flux adaptatif en change selon le débit).
    @Published var videoHeight: Int = 0
    @Published var controlsVisible = true
    @Published var failed: String?
    @Published var notice: String?
    /// Secondes restantes avant l'enchaînement automatique sur l'épisode suivant ; nul hors compte à rebours.
    @Published var nextCountdown: Int?
    /// Vrai quand la vidéo joue dans la petite fenêtre flottante de Lumio.
    @Published var isMini = false
    /// Vrai si le lecteur réduit a un sens pour ce contenu (pas pour l'audio seul).
    @Published var miniAvailable = false
    var onMiniChange: (Bool) -> Void = { _ in }
    private var miniPanel: MiniPanelController?
    /// Panneau ouvert au-dessus des commandes (pistes, épisodes, vitesse, qualité).
    @Published var panel: PlayerPanel?
    var onNext: () -> Void = {}
    private var endObserver: NSObjectProtocol?
    private var countdownTask: Task<Void, Never>?
    /// Position pointée sur la barre de progression (0 à 1), nulle hors survol.
    @Published var hoverFraction: Double?
    /// Image du film à l'endroit pointé ; reste nulle en streaming, où seule l'heure s'affiche.
    @Published var previewImage: NSImage?
    private var previewGenerator: AVAssetImageGenerator?
    private var previewCache: [Int: NSImage] = [:]
    private var previewTask: Task<Void, Never>?
    @Published var chapters: [Chapter] = []
    /// Retour visuel bref au centre de l'image (pause, ±10 s, volume…).
    @Published var flash: Flash?
    /// Appelé au début du compte à rebours, pour préparer la vidéo suivante pendant qu'il s'écoule.
    var onPrefetchNext: () -> Void = {}
    /// Ce qui suivrait maintenant : vrai pour une vidéo, faux pour un épisode du disque, nil s'il n'y a rien.
    /// Demandé au moment voulu, car la file d'attente peut changer pendant la lecture.
    var nextIsVideo: () -> Bool? = { nil }
    /// Question posée à la vidéo, et la réponse de Claude.
    @Published var askText = ""
    @Published var askBusy = false
    @Published var askAnswer: VideoAnswer?
    @Published var askError: String?
    @Published var askSelection = 0
    private var askedText = ""
    private var transcript: (text: String, truncated: Bool)?
    private var askTask: Task<Void, Never>?

    /// Sous-titres dont on tire la transcription : ceux de la langue d'origine, jamais une traduction automatique.
    var askSource: PlayerSubtitle? {
        let tracks = media.subtitles
        let original = media.originalLanguage?.split(separator: "-").first.map { $0.lowercased() }
        let manual = tracks.filter { !$0.automatic }
        if let original, let match = manual.first(where: { $0.code.lowercased().hasPrefix(original) }) { return match }
        if let original, let match = tracks.first(where: { $0.code.hasSuffix("-orig") && $0.code.lowercased().hasPrefix(original) }) { return match }
        return tracks.first { $0.code.hasSuffix("-orig") } ?? manual.first
    }

    /// Questions que Claude propose d'après la vidéo, demandées à l'ouverture du panneau.
    @Published var askIdeas: [String] = []
    @Published var askIdeasLoading = false
    /// Exemple affiché dans le champ vide : une question de plus sur cette vidéo, quand Claude en a proposé.
    @Published var askPlaceholder = L("Posez une question sur cette vidéo")
    private var askIdeasAsked = false
    private var ideasTask: Task<Void, Never>?

    // Commentaires YouTube : demandés à l'ouverture du panneau, gardés par tri le temps de la lecture.
    @Published var comments: [VideoComment] = []
    @Published var commentsTotal: Int?
    @Published var commentsLoading = false
    @Published var commentsError: String?
    @Published var commentSort: CommentSort = .top
    private var commentsCache: [CommentSort: [VideoComment]] = [:]
    private var commentsTask: Task<Void, Never>?

    /// Identifiant YouTube de ce qui est lu, s'il y en a un : un flux, ou une vidéo téléchargée par Lumio.
    var commentsVideoID: String? {
        if case .local = media.source { return nil }
        return media.video.id.count == 11 ? media.video.id : nil
    }

    func loadComments(sort: CommentSort, force: Bool = false) {
        guard let videoID = commentsVideoID else { return }
        if !force, sort == commentSort, commentsLoading { return }
        commentSort = sort
        commentsError = nil
        if !force, let cached = commentsCache[sort] {
            commentsTask?.cancel()
            comments = cached
            commentsLoading = false
            return
        }
        commentsTask?.cancel()
        commentsLoading = true
        commentsTask = Task { [weak self] in
            do {
                let loaded = try await Engine.comments(videoID: videoID, sort: sort)
                guard let self, !Task.isCancelled else { return }
                self.commentsCache[sort] = loaded.comments
                self.comments = loaded.comments
                if let total = loaded.total { self.commentsTotal = total }
                self.commentsLoading = false
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.comments = []
                self.commentsError = error.localizedDescription
                self.commentsLoading = false
            }
        }
    }

    /// Vrai tant que le panneau propose des questions plutôt qu'une réponse.
    var askSuggesting: Bool {
        askAnswer == nil && askError == nil && !askBusy && askText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Demande à Claude quelques questions propres à cette vidéo, une seule fois par lecture.
    func loadAskIdeas() {
        guard !askIdeasAsked, let source = askSource else { return }
        askIdeasAsked = true
        askIdeasLoading = true
        let title = media.video.title
        ideasTask = Task { [weak self] in
            let script = try? await self?.loadTranscript(from: source)
            var ideas: [String] = []
            if let script, !Task.isCancelled {
                ideas = (try? await ClaudeClient.videoQuestions(title: title, transcript: Transcript.sample(script.text))) ?? []
            }
            guard let self, !Task.isCancelled else { return }
            self.askIdeas = Array(ideas.prefix(4))
            if ideas.count > 4 { self.askPlaceholder = ideas[4] }
            self.askIdeasLoading = false
            self.askSelection = 0
        }
    }

    func ask(suggestion index: Int) {
        guard askIdeas.indices.contains(index) else { return }
        askText = askIdeas[index]
        submitAsk()
    }

    /// Transcription de la vidéo, lue une fois puis gardée.
    private func loadTranscript(from source: PlayerSubtitle) async throws -> (text: String, truncated: Bool) {
        if let transcript { return transcript }
        let raw: String
        if source.url.isFileURL {
            raw = (try? String(contentsOf: source.url, encoding: .utf8)) ?? ""
        } else {
            let (data, response) = try await URLSession.shared.data(from: source.url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            raw = String(decoding: data, as: UTF8.self)
        }
        let built = Transcript.build(vtt: raw)
        guard !built.text.isEmpty else { throw URLError(.cannotParseResponse) }
        transcript = built
        return built
    }

    /// Entrée dans le panneau : pose la question si elle est nouvelle, sinon va au passage choisi.
    func askActivate() {
        if askSuggesting { if !askIdeas.isEmpty { ask(suggestion: askSelection) }; return }
        let text = askText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, text != askedText || askAnswer == nil { submitAsk() } else { askJump() }
    }

    func askMove(_ step: Int) {
        let count = askSuggesting ? askIdeas.count : (askAnswer?.moments.count ?? 0)
        guard count > 0 else { return }
        askSelection = min(max(askSelection + step, 0), count - 1)
    }

    func askJump() {
        guard let moments = askAnswer?.moments, moments.indices.contains(askSelection) else { return }
        seek(to: moments[askSelection].seconds)
        if player.rate == 0 { player.playImmediately(atRate: rate) }
    }

    func submitAsk() {
        let question = askText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !askBusy else { return }
        guard let source = askSource else { askError = L("Cette vidéo n'a pas de sous-titres dans sa langue d'origine : impossible de la lire."); return }
        askedText = question
        askBusy = true
        askError = nil
        askAnswer = nil
        askSelection = 0
        let title = media.video.title, total = duration
        askTask?.cancel()
        askTask = Task { [weak self] in
            do {
                let script = try await self?.loadTranscript(from: source)
                guard let script, !Task.isCancelled else { return }
                let answer = try await ClaudeClient.askVideo(title: title, transcript: script.text, question: question, duration: total)
                guard let self, !Task.isCancelled else { return }
                self.askAnswer = script.truncated
                    ? VideoAnswer(text: L("{0} (Vidéo très longue : seul le début a été lu.)", answer.text), moments: answer.moments)
                    : answer
                self.askBusy = false
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.askBusy = false
                self.askError = error is URLError ? L("Les sous-titres n'ont pas pu être chargés : YouTube limite leur débit. Réessayez dans un instant.")
                                                  : error.localizedDescription
            }
        }
    }

    /// Passages signalés (sponsor, intro…) de la vidéo en cours, sautés à la lecture.
    @Published var segments: [SkipSegment] = []
    /// Passage qui vient d'être sauté : tant qu'il est affiché, on peut y revenir.
    @Published var skipped: SkipSegment?
    /// Passage signalé en cours de lecture, parce que l'utilisateur a choisi de le voir : on propose de le passer.
    @Published var skippable: SkipSegment?
    /// Passages que l'utilisateur a choisi de voir : ils ne sont plus sautés.
    private var keptSegments = Set<String>()
    private var skipInFlight = false
    private var lastSkip: (id: String, at: Date)?
    /// Passages sautés d'une traite (un sponsor suivi d'une intro) : « Revenir » ramène au début du premier.
    private var skipChain: (start: Double, end: Double, ids: [String])?

    struct Flash: Equatable {
        let id = UUID()
        let symbol: String
        let text: String
    }
    @Published var audioChoices: [AudioChoice] = []
    @Published var audioChoice: Int?
    private var audioGroup: AVMediaSelectionGroup?

    var onClose: () -> Void = {}
    private var cues: [Cue] = []
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var hideWork: DispatchWorkItem?
    private var subtitleTask: Task<Void, Never>?
    private var playerItem: AVPlayerItem
    /// Réduit le flux à la définition choisie dans le menu Qualité ; nil en automatique.
    private var variantFilter: HLSVariantFilter?

    init(media: PlayableMedia) {
        self.media = media
        duration = media.video.duration ?? 0
        chapters = media.chapters
        // Un flux YouTube passe toujours par le filtre, même en automatique : il retire les doublages
        // que YouTube glisse parmi les définitions.
        let asset: AVURLAsset
        if media.isStream {
            let filter = HLSVariantFilter(original: media.url, height: 0)
            asset = AVURLAsset(url: HLSVariantFilter.wrap(media.url))
            asset.resourceLoader.setDelegate(filter, queue: HLSVariantFilter.queue)
            variantFilter = filter
        } else {
            asset = AVURLAsset(url: media.url)
        }
        playerItem = AVPlayerItem(asset: asset)
        // Les sous-titres sont dessinés par l'app : on coupe ceux intégrés au fichier pour éviter le doublon.
        player.appliesMediaSelectionCriteriaAutomatically = false
        // Langue d'origine demandée avant même la première image, pour ne pas entendre un doublage au démarrage.
        if media.isStream, let original = media.originalLanguage {
            player.setMediaSelectionCriteria(
                AVPlayerMediaSelectionCriteria(preferredLanguages: [original], preferredMediaCharacteristics: nil),
                forMediaCharacteristic: .audible)
        }
        player.replaceCurrentItem(with: playerItem)
        // Le générateur d'images ne sait lire qu'un fichier : pas d'aperçu pour un flux en streaming.
        miniAvailable = media.kind == .video
        if !media.isStream, media.kind == .video {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 480, height: 480)
            // Tolérance large : on prend l'image clé la plus proche, ce qui est quasi instantané.
            generator.requestedTimeToleranceBefore = CMTime(seconds: 3, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 3, preferredTimescale: 600)
            previewGenerator = generator
        }
        let item = playerItem
        Task {
            if let group = try? await asset.loadMediaSelectionGroup(for: .legible) {
                item.select(nil, in: group)
            }
            if let loaded = try? await asset.load(.duration), loaded.seconds.isFinite, loaded.seconds > 0 {
                duration = loaded.seconds
            }
            await loadAudioChoices(asset: asset)
            await loadChapters(asset: asset)
        }
        observeItem()
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main
        ) { [weak self] current in
            MainActor.assumeIsolated { self?.tick(current.seconds) }
        }
        // Les touches arrivent par le routeur de l'app, qui sait si le lecteur couvre la fenêtre.
        KeyRouter.shared.player = self
        if media.startPosition > 5 {
            player.seek(to: CMTime(seconds: media.startPosition, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            time = media.startPosition
        }
        // La langue mémorisée n'est rechargée d'office que pour un fichier sur disque : en streaming,
        // chaque piste est une requête à YouTube, faite seulement à la demande.
        if media.localPath != nil {
            // Fichier du disque : on retrouve la piste par son libellé (« Français — Complets »),
            // identique d'un épisode à l'autre d'une même série.
            if let label = UserDefaults.standard.string(forKey: "localSubtitleLabel"),
               let match = media.subtitles.first(where: { $0.label == label }) {
                select(subtitle: match, remember: false)
            }
        } else if !media.isStream, let preferred = UserDefaults.standard.string(forKey: "subtitleLanguage"),
                  let match = media.subtitles.first(where: { $0.code == preferred }) {
            select(subtitle: match, remember: false)
        }
        // Sous le pilote de test, le son est coupé : une instance de test ne doit pas se faire entendre.
        if ProcessInfo.processInfo.environment["LUMIO_DEBUG"] != nil { player.isMuted = true }
        player.play()
        isPlaying = true
        pokeControls()
        loadSegments()
        DebugDriver.playerSponsors = { [weak self] in
            guard let self else { return "lecteur fermé" }
            let list = self.segments.map { "\($0.category) \(Int($0.start))–\(Int($0.end))" }.joined(separator: ", ")
            return "temps=\(String(format: "%.1f", self.time)) proposé=\(self.skippable?.category ?? "-") passé=\(self.skipped?.category ?? "-") gardés=\(self.keptSegments.count) segments=[\(list)]"
        }
        DebugDriver.playerUnskip = { [weak self] in self?.unskip() }
        DebugDriver.playerAsk = { [weak self] question in
            guard let self else { return "lecteur fermé" }
            if let question { self.panel = .ask; self.askText = question; self.submitAsk() }
            let moments = (self.askAnswer?.moments ?? []).map { "\(Int($0.seconds)) s \($0.label)" }.joined(separator: " | ")
            return "occupé=\(self.askBusy) lecture=\(self.player.rate != 0) temps=\(Int(self.time)) saisie=«\(self.askText)» source=\(self.askSource?.code ?? "-") transcription=\(self.transcript?.text.count ?? 0)c réponse=«\(self.askAnswer?.text ?? "-")» passages=[\(moments)] choix=\(self.askSelection) idées=\(self.askIdeas) exemple=«\(self.askPlaceholder)» erreur=\(self.askError ?? "aucune")"
        }
        DebugDriver.playerSkipNow = { [weak self] in self?.skipNow() }
        DebugDriver.playerToggleMini = { [weak self] in self?.toggleMini() }
        DebugDriver.playerTogglePlay = { [weak self] in self?.togglePlay() }
        DebugDriver.playerSelectSubtitle = { [weak self] index in
            // Sans mémoriser le choix : la préférence de l'utilisateur n'est pas touchée par un test.
            guard let self, self.media.subtitles.indices.contains(index) else { return }
            self.select(subtitle: self.media.subtitles[index], remember: false)
        }
        DebugDriver.playerMiniReport = { [weak self] in
            guard let self else { return "lecteur fermé" }
            return "fenêtres visibles=\(NSApp.windows.filter(\.isVisible).count) disponible=\(self.miniAvailable) réduit=\(self.isMini) lecture=\(self.player.rate != 0) temps=\(Int(self.time))s sous-titre=\(self.caption.count)c"
        }
        DebugDriver.playerSetQuality = { [weak self] height in self?.set(maxHeight: height) }
        DebugDriver.playerSetPanel = { [weak self] name in
            let panels: [String: PlayerPanel] = ["tracks": .tracks, "episodes": .episodes, "speed": .speed, "quality": .quality, "ask": .ask, "comments": .comments]
            self?.panel = panels[name]
            self?.pokeControls()
        }
        DebugDriver.playerSeekTo = { [weak self] seconds in self?.seek(to: seconds) }
        DebugDriver.playerHover = { [weak self] fraction in
            self?.pokeControls()
            self?.hover(fraction: fraction)
        }
        DebugDriver.playerSeekNearEnd = { [weak self] in
            guard let self, self.duration > 10 else { return }
            self.seek(to: self.duration - 4)
        }
        DebugDriver.playerReport = { [weak self] in
            guard let self else { return "lecteur fermé" }
            let item = self.playerItem
            return "statut=\(item.status.rawValue) temps=\(self.time) durée=\(self.duration) brut=\(self.player.currentTime().seconds) "
                + "image=\(Int(item.presentationSize.width))x\(Int(item.presentationSize.height)) contrôle=\(self.player.timeControlStatus.rawValue) "
                + "attente=\(self.player.reasonForWaitingToPlay?.rawValue ?? "-") échec=\(self.failed ?? "aucun") "
                + "erreur=\(item.error?.localizedDescription ?? "aucune") journal=\(item.errorLog()?.events.last?.errorComment ?? "-") reprise=\(self.media.startPosition) "
                + "détail=\((item.error as NSError?).map { "\($0.domain) \($0.code) sous-jacente=\(($0.userInfo[NSUnderlyingErrorKey] as? NSError).map { "\($0.domain) \($0.code)" } ?? "-") raison=\($0.localizedFailureReason ?? "-")" } ?? "-") "
                + "audio=\(self.audioChoices.map(\.label)) choisie=\(self.audioChoice.map(String.init) ?? "-") fichier=\(self.media.url.lastPathComponent) "
                + "sous-titre=\(self.subtitle?.label ?? "aucun") texte=\(self.caption.count)c compte=\(self.nextCountdown.map(String.init) ?? "-") "
                + "ips=\(item.tracks.filter { $0.assetTrack?.mediaType == .video }.map { String(format: "%.1f", $0.currentVideoFrameRate) }) "
                + "chapitres=\(self.chapters.count) planches=\(self.media.storyboard?.sheets.count ?? 0) aperçu=\(self.previewImage.map { "\(Int($0.size.width))x\(Int($0.size.height))" } ?? "aucun") "
                + "volume=\(self.volume) retour=\(self.flash?.text ?? "-") suite=\(self.media.upNext?.title ?? "-") "
                + "écran=\(NSApp.keyWindow?.screen?.maximumFramesPerSecond ?? 0)Hz"
        }
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite else { return }
        time = seconds
        isPlaying = player.rate != 0
        isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        let height = Int(playerItem.presentationSize.height.rounded())
        if height != videoHeight {
            videoHeight = height
            DebugDriver.videoHeight = height
        }
        let active = cues.last { $0.start <= seconds && seconds < $0.end }?.text ?? ""
        if active != caption { caption = active }
        let inside = skipInFlight ? nil
            : segments.first { keptSegments.contains($0.id) && seconds >= $0.start && seconds < $0.end - 1 }
        if inside != skippable { skippable = inside }
        if !skipInFlight, player.rate != 0,
           let segment = segments.first(where: { !keptSegments.contains($0.id) && seconds >= $0.start && seconds < $0.end - 0.5 }) {
            skip(segment)
        }
    }

    /// Charge les passages à sauter : seulement pour une vidéo YouTube, jamais pour un fichier du disque.
    private func loadSegments() {
        guard Sponsors.enabled, media.localPath == nil, media.video.id.count == 11 else { return }
        let videoID = media.video.id
        Task { [weak self] in
            let found = await Sponsors.shared.segments(for: videoID)
            self?.segments = found
        }
    }

    /// Saute un passage signalé. Ne passe pas par `seek(to:)` : l'enchaînement automatique doit survivre
    /// au saut d'un générique de fin, et l'arrivée ne doit jamais retomber avant la fin du passage.
    private func skip(_ segment: SkipSegment) {
        // Deux sauts du même passage coup sur coup : le lecteur n'arrive pas à en sortir, on le laisse jouer.
        if let last = lastSkip, last.id == segment.id, Date().timeIntervalSince(last.at) < 3 {
            keptSegments.insert(segment.id)
            return
        }
        lastSkip = (segment.id, Date())
        let target = duration > 0 ? min(segment.end, max(duration - 0.2, 0)) : segment.end
        skipInFlight = true
        time = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: CMTime(seconds: 1, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.skipInFlight = false }
        }
        // Un passage qui commence là où le saut précédent arrivait prolonge ce saut.
        var shown = segment
        if let chain = skipChain, let first = skipped, segment.start <= chain.end + 1 {
            skipChain = (chain.start, target, chain.ids + [segment.id])
            shown = first
        } else {
            skipChain = (segment.start, target, [segment.id])
        }
        skipped = shown
        let chainEnd = target
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in
            if self?.skipped == shown, self?.skipChain?.end == chainEnd { self?.skipped = nil }
        }
    }

    /// Passe le passage signalé en cours de lecture, et ceux qui le prolongent sans interruption.
    func skipNow() {
        guard let segment = skippable else { return }
        var end = segment.end
        for other in segments where other.start <= end + 1 && other.end > end && other.start >= segment.start { end = other.end }
        let target = duration > 0 ? min(end, max(duration - 0.2, 0)) : end
        skippable = nil
        skipped = nil
        skipChain = nil
        skipInFlight = true
        time = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: CMTime(seconds: 1, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.skipInFlight = false }
        }
    }

    /// Revient au début du passage qui vient d'être sauté, et le laisse jouer.
    func unskip() {
        guard let segment = skipped else { return }
        let chain = skipChain ?? (segment.start, segment.end, [segment.id])
        skipped = nil
        skipChain = nil
        keptSegments.formUnion(chain.ids)
        seek(to: chain.start)
    }

    /// Renvoie vrai si la touche n'a pas été traitée.
    func handle(key event: NSEvent) -> Bool {
        if isMini { return true }
        if event.modifierFlags.contains(.command) { return true }
        // Chiffres de la rangée du haut, repérés par leur touche : sur un clavier français ils ne
        // donnent un chiffre qu'avec Maj. 1 à 9 sautent à 10–90 %, 0 revient au début.
        let digits: [UInt16: Double] = [29: 0, 18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9]
        switch event.keyCode {
        case 49: togglePlay()
        case 123: seek(by: -10); show(flash: "gobackward.10", L("−10 s"))
        case 124: seek(by: 10); show(flash: "goforward.10", L("+10 s"))
        case 126: nudgeVolume(by: 0.1)
        case 125: nudgeVolume(by: -0.1)
        case 36, 76:
            // Entrée revient au passage qui vient d'être sauté ; sinon la touche n'est pas pour le lecteur.
            if skipped != nil { unskip() } else if skippable != nil { skipNow() } else { return true }
        case 53:
            // Échap ferme d'abord le panneau ouvert, puis le plein écran, puis le lecteur.
            if panel != nil { panel = nil }
            // En mode TV le plein écran est l'état normal : Échap ferme directement le lecteur.
            else if !TVMode.isOn, NSApp.keyWindow?.styleMask.contains(.fullScreen) == true { toggleFullScreen() }
            else { onClose() }
        default:
            if let tenth = digits[event.keyCode], duration > 0 {
                seek(to: duration * tenth / 10)
                show(flash: "arrow.right.to.line", tenth == 0 ? L("Début") : L("{0} %", Int(tenth * 10)))
                break
            }
            // Lettres repérées par leur caractère, pour rester au bon endroit sur tout clavier.
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "k": togglePlay()
            case "j": seek(by: -10); show(flash: "gobackward.10", L("−10 s"))
            case "l": seek(by: 10); show(flash: "goforward.10", L("+10 s"))
            case "f": toggleFullScreen()
            case "m": toggleMute()
            case "r" where skipped != nil: unskip()
            case "r" where skippable != nil: skipNow()
            default: return true
            }
        }
        pokeControls()
        return false
    }

    func show(flash symbol: String, _ text: String = "") {
        let shown = Flash(symbol: symbol, text: text)
        flash = shown
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
            if self?.flash?.id == shown.id { self?.flash = nil }
        }
    }

    private var volumeBeforeMute: Float = 1

    func toggleMute() {
        if volume > 0 {
            volumeBeforeMute = volume
            volume = 0
        } else {
            volume = volumeBeforeMute > 0 ? volumeBeforeMute : 1
        }
        showVolume()
    }

    func nudgeVolume(by delta: Float) {
        volume = min(1, max(0, volume + delta))
        showVolume()
    }

    private func showVolume() {
        show(flash: volume == 0 ? "speaker.slash.fill" : (volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"),
             L("{0} %", Int((volume * 100).rounded())))
    }

    /// Chapitres inscrits dans le fichier (téléchargement, film) ; ceux d'un flux sont déjà connus.
    private func loadChapters(asset: AVURLAsset) async {
        guard chapters.isEmpty, !media.isStream else { return }
        let languages = (try? await asset.load(.availableChapterLocales))?.map(\.identifier) ?? []
        guard let groups = try? await asset.loadChapterMetadataGroups(bestMatchingPreferredLanguages: languages.isEmpty ? ["fr", "en"] : languages),
              groups.count > 1 else { return }
        var loaded: [Chapter] = []
        for (index, group) in groups.enumerated() {
            let titleItem = group.items.first { $0.commonKey == .commonKeyTitle }
            let title = (try? await titleItem?.load(.stringValue)) ?? nil
            loaded.append(Chapter(start: group.timeRange.start.seconds, title: title ?? L("Chapitre {0}", index + 1)))
        }
        chapters = loaded
    }

    /// Chapitre en cours à un instant donné.
    func chapter(at seconds: Double) -> Chapter? {
        chapters.last { $0.start <= seconds + 0.01 }
    }

    func togglePlay() {
        cancelNext() // l'utilisateur reprend la main : pas d'enchaînement automatique
        if player.rate == 0 {
            if duration > 0, time >= duration - 0.5 { seek(to: 0) }
            player.playImmediately(atRate: rate)
        } else {
            player.pause()
        }
        isPlaying = player.rate != 0
        show(flash: isPlaying ? "play.fill" : "pause.fill")
    }

    func seek(by delta: Double) { seek(to: time + delta) }

    func seek(to seconds: Double) {
        cancelNext() // un déplacement pendant le compte à rebours l'annule
        let target = max(0, min(seconds, max(duration - 0.2, 0)))
        time = target
        // L'utilisateur se place lui-même dans un passage signalé : il veut le voir.
        if let segment = segments.first(where: { target >= $0.start && target < $0.end }) { keptSegments.insert(segment.id) }
        skipped = nil
        // En streaming, une tolérance large évite de recharger un segment pour un écart minime.
        let tolerance = media.isStream ? CMTime(seconds: 1, preferredTimescale: 600) : .zero
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: tolerance, toleranceAfter: tolerance)
    }

    func set(rate newRate: Float) {
        rate = newRate
        if player.rate != 0 { player.rate = newRate }
    }

    private func observeItem() {
        statusObserver?.invalidate()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        statusObserver = playerItem.observe(\.status) { [weak self] observed, _ in
            guard observed.status == .failed else { return }
            let message = observed.error?.localizedDescription ?? L("Lecture impossible")
            DispatchQueue.main.async { self?.failed = message }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: playerItem, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reachedEnd() }
        }
    }

    /// Impose une définition à un flux adaptatif ; 0 laisse le lecteur choisir selon le débit.
    /// Le lecteur ne sait que plafonner : pour tenir la définition demandée, le flux est rechargé
    /// réduit à cette seule définition, à la position en cours.
    func set(maxHeight height: Int) {
        guard height != maxHeight, media.isStream else { return }
        maxHeight = height
        let position = player.currentTime()
        let wasPlaying = player.rate != 0
        let chosenAudio = audioChoice
        let filter = HLSVariantFilter(original: media.url, height: height)
        let asset = AVURLAsset(url: HLSVariantFilter.wrap(media.url))
        asset.resourceLoader.setDelegate(filter, queue: HLSVariantFilter.queue)
        variantFilter = filter
        playerItem = AVPlayerItem(asset: asset)
        observeItem()
        player.replaceCurrentItem(with: playerItem)
        if position.seconds.isFinite, position.seconds > 0 {
            player.seek(to: position, toleranceBefore: CMTime(seconds: 1, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 1, preferredTimescale: 600))
        }
        if wasPlaying { player.rate = rate }
        let item = playerItem
        Task {
            if let group = try? await asset.loadMediaSelectionGroup(for: .legible) { item.select(nil, in: group) }
            await loadAudioChoices(asset: asset)
            // Un doublage choisi à la main reste choisi après le changement de définition.
            if let chosenAudio, chosenAudio != audioChoice { select(audio: chosenAudio, remember: false) }
        }
    }

    func select(subtitle track: PlayerSubtitle?, remember: Bool = true) {
        subtitleTask?.cancel()
        subtitle = track
        caption = ""
        cues = []
        if remember {
            // Les fichiers du disque ont leur propre préférence, pour ne pas écraser celle des vidéos YouTube.
            if media.localPath != nil {
                UserDefaults.standard.set(track?.label, forKey: "localSubtitleLabel")
            } else {
                UserDefaults.standard.set(track?.code, forKey: "subtitleLanguage")
            }
        }
        guard let track else { return }
        if track.url.isFileURL {
            if let text = try? String(contentsOf: track.url, encoding: .utf8) { cues = VTT.parse(text) }
            return
        }
        subtitleTask = Task { [weak self] in
            let loaded: [Cue]? = await {
                guard let (data, response) = try? await URLSession.shared.data(from: track.url),
                      (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                return VTT.parse(String(decoding: data, as: UTF8.self))
            }()
            guard let self, !Task.isCancelled, self.subtitle == track else { return }
            if let loaded, !loaded.isEmpty {
                self.cues = loaded
            } else {
                self.subtitle = nil
                self.show(notice: L("Sous-titres indisponibles pour l'instant : YouTube limite leur débit."))
            }
        }
    }

    private func show(notice text: String) {
        notice = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.notice == text { self?.notice = nil }
        }
    }

    /// Liste les pistes audio et rétablit la langue choisie la dernière fois.
    private func loadAudioChoices(asset: AVURLAsset) async {
        guard let group = try? await asset.loadMediaSelectionGroup(for: .audible), group.options.count > 1 else { return }
        audioGroup = group
        audioChoices = group.options.enumerated().map { index, option in
            AudioChoice(id: index, label: option.displayName, language: option.extendedLanguageTag ?? option.locale?.identifier)
        }
        // Une vidéo YouTube démarre dans sa langue d'origine, jamais sur un doublage : la langue mémorisée
        // ne vaut que pour les fichiers du disque.
        if media.isStream, let original = media.originalLanguage,
           let match = audioChoices.first(where: { $0.language?.lowercased() == original.lowercased() })
               ?? audioChoices.first(where: { Self.sameLanguage($0.language, original) }) {
            select(audio: match.id, remember: false)
            return
        }
        let preferred = UserDefaults.standard.string(forKey: "audioLanguage")
        if let preferred, let match = audioChoices.first(where: { Self.sameLanguage($0.language, preferred) }) {
            select(audio: match.id, remember: false)
        } else if let current = playerItem.currentMediaSelection.selectedMediaOption(in: group),
                  let index = group.options.firstIndex(of: current) {
            audioChoice = index
        } else {
            audioChoice = 0
        }
    }

    /// « fre », « fra » et « fr » désignent la même langue.
    private static func sameLanguage(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return false }
        let fold: (String) -> String = { Locale(identifier: $0).language.languageCode?.identifier ?? String($0.prefix(2)).lowercased() }
        return fold(a) == fold(b)
    }

    func select(audio index: Int, remember: Bool = true) {
        guard let group = audioGroup, group.options.indices.contains(index) else { return }
        playerItem.select(group.options[index], in: group)
        audioChoice = index
        // Un doublage choisi sur une vidéo YouTube vaut pour cette vidéo seulement.
        if remember, !media.isStream, let language = audioChoices.first(where: { $0.id == index })?.language {
            UserDefaults.standard.set(language, forKey: "audioLanguage")
        }
    }

    // MARK: Lecteur réduit

    private func setMini(_ value: Bool) {
        guard isMini != value else { return }
        isMini = value
        if value { panel = nil }
        onMiniChange(value)
        if !value { pokeControls() }
    }

    /// Ouvre ou referme la petite fenêtre flottante. C'est une fenêtre de Lumio, pas celle de macOS :
    /// sa barre de progression, ses boutons et ses sous-titres sont les nôtres.
    func toggleMini() {
        if isMini { closeMini() } else { openMini() }
    }

    func openMini() {
        guard miniAvailable, miniPanel == nil else { return }
        if NSApp.keyWindow?.styleMask.contains(.fullScreen) == true { toggleFullScreen() }
        miniPanel = MiniPanelController(model: self)
        setMini(true)
    }

    func closeMini() {
        miniPanel?.close()
        miniPanel = nil
        setMini(false)
    }

    /// Survol de la barre : affiche l'heure pointée et, pour un fichier, l'image correspondante.
    func hover(fraction: Double?) {
        hoverFraction = fraction
        previewTask?.cancel()
        guard let fraction, duration > 0 else {
            if fraction == nil { previewImage = nil }
            return
        }
        guard let generator = previewGenerator else {
            hoverStoryboard(seconds: fraction * duration)
            return
        }
        // Une image par tranche de 5 secondes suffit, et évite de redemander la même sans cesse.
        let bucket = Int(fraction * duration / 5)
        if let cached = previewCache[bucket] {
            previewImage = cached
            return
        }
        generator.cancelAllCGImageGeneration()
        previewTask = Task { [weak self] in
            let time = CMTime(seconds: Double(bucket) * 5 + 2.5, preferredTimescale: 600)
            guard let result = try? await generator.image(at: time), !Task.isCancelled, let self else { return }
            let image = NSImage(cgImage: result.image, size: .zero)
            if self.previewCache.count > 120 { self.previewCache.removeAll() }
            self.previewCache[bucket] = image
            // L'utilisateur a pu bouger entre-temps : on n'affiche que si la tranche est toujours la bonne.
            if let current = self.hoverFraction, Int(current * self.duration / 5) == bucket { self.previewImage = image }
        }
    }

    /// En streaming, l'image vient des planches de vignettes de YouTube : on charge la planche (une
    /// requête, puis elle reste en cache) et on y découpe la case voulue.
    private func hoverStoryboard(seconds: Double) {
        guard let board = media.storyboard, let tile = board.tile(at: seconds),
              let url = URL(string: board.sheets[tile.sheet].url) else { return }
        let bucket = -(tile.sheet * 1000 + tile.index) - 1
        if let cached = previewCache[bucket] {
            previewImage = cached
            return
        }
        previewTask = Task { [weak self] in
            guard let sheet = await ImageStore.shared.load([url]), !Task.isCancelled, let self,
                  let whole = sheet.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
            // La dernière planche peut être plus courte : la taille d'une case se déduit de la grille prévue.
            let width = CGFloat(board.width), height = CGFloat(board.height)
            let scale = CGFloat(whole.width) / (width * CGFloat(board.columns))
            let rect = CGRect(x: CGFloat(tile.index % board.columns) * width * scale,
                              y: CGFloat(tile.index / board.columns) * height * scale,
                              width: width * scale, height: height * scale)
            guard let cut = whole.cropping(to: rect) else { return }
            let image = NSImage(cgImage: cut, size: .zero)
            if self.previewCache.count > 240 { self.previewCache.removeAll() }
            self.previewCache[bucket] = image
            if let current = self.hoverFraction, let now = board.tile(at: current * self.duration),
               now.sheet == tile.sheet, now.index == tile.index { self.previewImage = image }
        }
    }

    /// Fin de l'épisode : s'il y en a un suivant, il démarre après un court compte à rebours annulable.
    private func reachedEnd() {
        isPlaying = false
        controlsVisible = true
        let enabled = UserDefaults.standard.object(forKey: "autoplayNext") as? Bool ?? true
        guard enabled, let video = nextIsVideo(), nextCountdown == nil else { return }
        onPrefetchNext()
        nextCountdown = video ? 8 : 6
        countdownTask = Task { [weak self] in
            while let remaining = self?.nextCountdown, remaining > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled, let self, self.nextCountdown != nil else { return }
                self.nextCountdown = remaining - 1
            }
            guard !Task.isCancelled, let self, self.nextCountdown == 0 else { return }
            self.nextCountdown = nil
            self.onNext()
        }
    }

    func cancelNext() {
        countdownTask?.cancel()
        nextCountdown = nil
    }

    func playNextNow() {
        countdownTask?.cancel()
        nextCountdown = nil
        onNext()
    }

    func toggleFullScreen() {
        NSApp.keyWindow?.toggleFullScreen(nil)
    }

    /// Affiche les commandes, puis les masque après 3 s de lecture sans mouvement.
    func pokeControls() {
        if !controlsVisible { controlsVisible = true }
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isPlaying, self.nextCountdown == nil, self.panel == nil else { return }
            self.controlsVisible = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    func shutdown() -> Double {
        hideWork?.cancel()
        subtitleTask?.cancel()
        askTask?.cancel()
        ideasTask?.cancel()
        commentsTask?.cancel()
        countdownTask?.cancel()
        previewTask?.cancel()
        miniPanel?.close()
        miniPanel = nil
        previewGenerator?.cancelAllCGImageGeneration()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if KeyRouter.shared.player === self { KeyRouter.shared.player = nil }
        timeObserver = nil
        statusObserver = nil
        player.replaceCurrentItem(with: nil)
        return time
    }
}

/// Vue qui héberge le calque vidéo. Un calque `AVPlayerLayer` nu (plutôt qu'`AVPlayerView`) est
/// nécessaire pour détacher la vidéo en image dans l'image avec nos propres commandes.
final class PlayerLayerView: NSView {
    let playerLayer = AVPlayerLayer()

    init(player: AVPlayer) {
        super.init(frame: .zero)
        // Pour une vue qui fournit son propre calque, il s'affecte avant `wantsLayer`.
        layer = CALayer()
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) { fatalError("non pris en charge") }

    override func layout() {
        super.layout()
        // Sans animation implicite : le calque suit la fenêtre au pixel près pendant un redimensionnement.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        // À l'échelle de l'écran : sans cela, sur un écran Retina, le lecteur croirait la surface
        // deux fois plus petite et choisirait une qualité de streaming inférieure.
        playerLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
    }
}

/// Surface vidéo du grand lecteur. `AVPlayerView` (sans ses commandes) plutôt qu'un calque nu : c'est lui
/// qui cale l'affichage des images sur l'écran, et la lecture y est nettement plus fluide.
/// Débranchée pendant le mode réduit, pour que le lecteur n'alimente qu'une sortie à la fois.
struct PlayerSurface: NSViewRepresentable {
    let model: PlayerModel
    let attached: Bool

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.allowsPictureInPicturePlayback = false
        view.player = attached ? model.player : nil
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        let wanted = attached ? model.player : nil
        if view.player !== wanted { view.player = wanted }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) { view.player = nil }
}

// MARK: - Vue

struct PlayerView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var local: LocalLibrary
    @EnvironmentObject var artwork: ArtworkLibrary
    @EnvironmentObject var queue: PlayQueue
    @StateObject private var model: PlayerModel
    /// Vrai après un instant de pause : l'écran de pause se déploie.
    @State private var pauseShown = false

    init(media: PlayableMedia) {
        _model = StateObject(wrappedValue: PlayerModel(media: media))
    }

    private var media: PlayableMedia { model.media }

    /// Vidéo qui suivra : la tête de la file d'attente d'abord, sinon celle de la liste d'origine.
    private var nextVideo: VideoSummary? { queue.videos.first ?? media.upNext }
    /// Épisode suivant du disque, quand la file ne passe pas devant.
    private var nextLocal: String? { queue.videos.isEmpty ? media.nextLocalPath : nil }

    private func playNext() {
        if !queue.videos.isEmpty {
            Task { await state.playQueueHead() }
        } else if let next = media.nextLocalPath {
            Task { await state.playLocal(path: next) }
        } else if let next = media.upNext {
            Task { await state.watch(next) }
        }
    }

    var body: some View {
        ZStack {
            Color.black
            if media.kind == .audio {
                RemoteImage(urls: media.images).blur(radius: 50).opacity(0.5)
                Color.clear
                    .frame(width: 480, height: 270)
                    .overlay(RemoteImage(urls: media.images))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .shadow(radius: 30)
            } else {
                PlayerSurface(model: model, attached: !model.isMini)
            }

            // Tout ce qui se dessine par-dessus l'image suit l'échelle de l'interface (mode TV). La
            // surface vidéo, elle, reste en dehors : aucune transformation ne doit la toucher.
            ZStack {
                // Zone de clic : lecture / pause, double clic : plein écran.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.toggleFullScreen() }
                    .onTapGesture {
                        // Un clic dans l'image ferme d'abord le panneau ouvert.
                        if model.panel != nil { model.panel = nil } else { model.togglePlay() }
                        model.pokeControls()
                    }

                if model.isBuffering, model.failed == nil {
                    ProgressView().controlSize(.large).allowsHitTesting(false)
                }

                if let flash = model.flash {
                    VStack(spacing: 6) {
                        Image(systemName: flash.symbol).font(.system(size: 34, weight: .semibold))
                        if !flash.text.isEmpty {
                            Text(flash.text).font(.system(size: 14, weight: .bold).monospacedDigit())
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(minWidth: 96, minHeight: 96)
                    .padding(.horizontal, 10)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
                    .id(flash.id)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }

                if !model.caption.isEmpty || model.notice != nil {
                    VStack {
                        Spacer()
                        Text(model.notice ?? model.caption)
                            .font(.system(size: model.notice == nil ? 24 : 14, weight: .medium))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 6))
                            .shadow(color: .black, radius: 3)
                            .padding(.horizontal, 80)
                            .padding(.bottom, model.controlsVisible ? 104 : 48)
                    }
                    .allowsHitTesting(false)
                }

                if let failed = model.failed {
                    if media.isStream {
                        EmptyState(symbol: "exclamationmark.triangle", title: L("Lecture en streaming impossible"),
                                   message: L("{0}\nLe lien fourni par YouTube a peut-être expiré : rouvrez la vidéo, ou téléchargez-la.", failed),
                                   actionTitle: L("Fermer")) { close() }
                    } else {
                        EmptyState(symbol: "exclamationmark.triangle", title: L("Lecture impossible"),
                                   message: media.localPath == nil ? failed
                                       : L("{0}\nLe lecteur de macOS ne sait pas lire ce format vidéo.", failed),
                                   actionTitle: L("Ouvrir dans le lecteur par défaut")) {
                            NSWorkspace.shared.open(media.localPath.map(URL.init(fileURLWithPath:)) ?? media.url)
                            close()
                        }
                    }
                }

                if pauseShown, model.failed == nil, model.nextCountdown == nil, model.panel == nil {
                    PlayerPauseInfo(model: model, localOverview: localOverview, next: nextVideo) { _ in playNext() }
                        .transition(.opacity)
                }

                controls
                    .opacity(model.controlsVisible ? 1 : 0)
                    .animation(.easeOut(duration: 0.25), value: model.controlsVisible)
                    .animation(.easeOut(duration: 0.18), value: model.flash)

                if let panel = model.panel {
                    if panel == .comments {
                        // Les commentaires occupent une colonne sur toute la hauteur, à droite de l'image.
                        panelView(panel)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                            .padding(.trailing, 22)
                            .padding(.top, 80)
                            .padding(.bottom, 92)
                            .transition(.opacity.combined(with: .move(edge: .trailing)))
                    } else {
                        panelView(panel)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                            .padding(.trailing, 22)
                            .padding(.bottom, 92)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }

                if let skipped = model.skipped, model.nextCountdown == nil, model.panel == nil, model.failed == nil {
                    Button { model.unskip() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "forward.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.skip)
                            Text(skipped.label).font(.system(size: 13, weight: .medium))
                            Text(L("Revenir")).font(.system(size: 13, weight: .bold))
                            Text("⏎").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help(L("Revenir au passage sauté (Entrée ou R)"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 28)
                    .padding(.bottom, 96)
                    .transition(.opacity)
                }

                if model.skipped == nil, let skippable = model.skippable, model.nextCountdown == nil, model.panel == nil, model.failed == nil {
                    Button { model.skipNow() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "forward.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.skip)
                            Text(skippable.skipTitle).font(.system(size: 13, weight: .bold))
                            Text("⏎").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help(L("Passer ce passage (Entrée ou R)"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 28)
                    .padding(.bottom, 96)
                    .transition(.opacity)
                }

                if let countdown = model.nextCountdown {
                    nextCard(countdown)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.trailing, 28)
                        .padding(.bottom, 84)
                        .transition(.opacity)
                }
        
            }
            .modifier(InterfaceScale())
        }
        .onContinuousHover { phase in
            if case .active = phase { model.pokeControls() }
        }
        .animation(.easeOut(duration: 0.35), value: pauseShown)
        // L'écran de pause attend un instant : une pause brève (un clic, un saut) ne le fait pas surgir.
        .task(id: model.isPlaying) {
            pauseShown = false
            guard !model.isPlaying else { return }
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            let ended = model.duration > 0 && model.time >= model.duration - 1
            if !Task.isCancelled, !model.isPlaying, model.time > 1, !ended { pauseShown = true }
        }
        // Avatar et nombre d'abonnés de la chaîne, pour le bandeau du haut.
        .task {
            if let channelID = media.video.channelID { await state.loadChannelArt(id: channelID) }
        }
        .onAppear {
            model.onClose = close
            model.onMiniChange = { state.playerMinimized = $0 }
            // Le lecteur précédent était en mode réduit : celui-ci y repasse dès que sa vidéo est prête.
            if state.pendingMini {
                state.pendingMini = false
                model.openMini()
            }
            // L'état affiché suit ce lecteur-ci, quel que soit l'ordre dans lequel l'ancien disparaît.
            state.playerMinimized = model.isMini
            model.onNext = { playNext() }
            model.nextIsVideo = {
                if state.queue.videos.first != nil || (media.nextLocalPath == nil && media.upNext != nil) { return true }
                return media.nextLocalPath != nil ? false : nil
            }
            // L'analyse de la vidéo suivante prend quelques secondes : autant la faire pendant le compte à rebours.
            model.onPrefetchNext = {
                guard let next = state.queue.videos.first ?? (media.nextLocalPath == nil ? media.upNext : nil) else { return }
                Task { _ = try? await state.loadDetail(next) }
            }
        }
        .onDisappear {
            // Si un autre lecteur a déjà pris la suite, c'est lui qui décide de l'état réduit.
            if state.playing == nil { state.playerMinimized = false }
            savePosition()
            _ = model.shutdown()
        }
        // Quitter l'app pendant la lecture ne doit pas faire perdre la position.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            savePosition()
        }
    }

    /// Mémorise la position, sauf après un échec ou sans lecture réelle : un lien expiré
    /// laisserait sinon une position nulle écraser la précédente.
    private func savePosition() {
        guard model.failed == nil, model.time > 1 else { return }
        switch media.source {
        case .library(let id):
            library.updatePosition(id, position: model.time)
        case .stream:
            state.history.record(media.video, position: model.time, duration: model.duration)
        case .local(let path, _):
            state.local.record(path: path, position: model.time, duration: model.duration)
        }
    }

    private func close() {
        // En mode TV, la fenêtre reste en plein écran quand le lecteur se ferme.
        if !TVMode.isOn, NSApp.keyWindow?.styleMask.contains(.fullScreen) == true { model.toggleFullScreen() }
        state.playing = nil
    }

    /// Résumé de l'épisode en cours chez TMDB, quand la série y a été reconnue.
    private var localOverview: String? {
        guard let path = media.localPath, let series = currentSeries,
              let episode = series.episodes.first(where: { $0.path == path }) else { return nil }
        return artwork.artwork(for: series)?.episode(season: episode.season, number: episode.number)?.overview
    }

    /// Aperçu de l'endroit pointé sur la barre : l'image s'il y en a une, et l'heure.
    private func previewCard(seconds: Double) -> some View {
        VStack(spacing: 6) {
            if let image = model.previewImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 200, height: 114)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.6), radius: 10, y: 4)
            }
            VStack(spacing: 2) {
                if let chapter = model.chapter(at: seconds) {
                    Text(chapter.title).font(.system(size: 12, weight: .semibold)).lineLimit(1).frame(maxWidth: 260)
                }
                Text(Fmt.duration(seconds).isEmpty ? "0:00" : Fmt.duration(seconds))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
            }
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 4))
        }
        .fixedSize()
    }

    private func nextCard(_ countdown: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(nextLocal != nil ? L("Épisode suivant dans {0} s", countdown) : L("Vidéo suivante dans {0} s", countdown)).font(.system(size: 13.5, weight: .semibold))
            if nextLocal == nil, let next = nextVideo {
                HStack(spacing: 10) {
                    Color.clear.frame(width: 96, height: 54)
                        .overlay(RemoteImage(urls: next.cardImages))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(next.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
                        Text(next.channel ?? "").font(.system(size: 11.5)).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                }
                .frame(width: 290, alignment: .leading)
            }
            HStack(spacing: 8) {
                Button { model.playNextNow() } label: { Label(L("Lire"), systemImage: "play.fill") }
                    .buttonStyle(PrimaryButtonStyle())
                Button(L("Annuler")) { model.cancelNext() }
                    .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.16), text: .white))
            }
        }
        .padding(16)
        .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.14)))
    }

    private var controls: some View {
        VStack(spacing: 0) {
            PlayerTopInfo(model: model, close: close)

            Spacer().allowsHitTesting(false)

            VStack(spacing: 10) {
                // Barre de progression d'un trait, avec le temps restant à droite.
                HStack(spacing: 12) {
                    Scrubber(value: model.time, total: model.duration,
                             marks: model.duration > 0 ? model.chapters.dropFirst().map { $0.start / model.duration } : [],
                             ranges: model.duration > 0 ? model.segments.map { ($0.start / model.duration)...($0.end / model.duration) } : [],
                             onHover: { model.hover(fraction: $0) }) {
                        model.seek(to: $0); model.pokeControls()
                    }
                    .overlay(alignment: .topLeading) {
                        GeometryReader { geo in
                            if let fraction = model.hoverFraction, model.duration > 0 {
                                // La carte suit le pointeur, sans jamais dépasser les bords de la barre.
                                let half: CGFloat = model.previewImage == nil ? 34 : 104
                                previewCard(seconds: fraction * model.duration)
                                    .position(x: min(max(geo.size.width * fraction, half), max(geo.size.width - half, half)),
                                              y: model.previewImage == nil ? -22 : -82)
                            }
                        }
                        .allowsHitTesting(false)
                    }
                    Text(Fmt.duration(max(model.duration - model.time, 0)).isEmpty ? "0:00" : Fmt.duration(max(model.duration - model.time, 0)))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }

                HStack(spacing: 22) {
                    HStack(spacing: 22) {
                        playerButton(model.isPlaying ? "pause.fill" : "play.fill", size: 25) { model.togglePlay() }
                        playerButton("gobackward.10", size: 23) { model.seek(by: -10) }
                        playerButton("goforward.10", size: 23) { model.seek(by: 10) }
                        VolumeControl(model: model)
                    }

                    // Entre les deux groupes de boutons : le chapitre en cours (le titre est dans le bandeau du haut).
                    Text(model.chapter(at: model.time)?.title ?? "")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity)
                        .allowsHitTesting(false)

                    HStack(spacing: 22) {
                        if nextLocal != nil {
                            playerButton("forward.end", size: 23) { playNext() }
                                .help(L("Épisode suivant"))
                        } else if let next = nextVideo {
                            playerButton("forward.end", size: 23) { playNext() }
                                .help(L("Vidéo suivante : {0}", next.title))
                        }
                        if currentSeries != nil {
                            panelButton(.episodes, "rectangle.stack", help: L("Épisodes"))
                        }
                        if media.isStream { panelButton(.quality, "dial.medium", help: L("Qualité")) }
                        if !media.subtitles.isEmpty || model.audioChoices.count > 1 {
                            panelButton(.tracks, model.subtitle == nil ? "captions.bubble" : "captions.bubble.fill",
                                        help: L("Audio et sous-titres"))
                        }
                        panelButton(.speed, "speedometer", help: L("Vitesse"))
                        if state.aiEnabled, model.askSource != nil {
                            panelButton(.ask, "sparkles", help: L("Poser une question à la vidéo"))
                        }
                        if model.commentsVideoID != nil {
                            panelButton(.comments, model.panel == .comments ? "bubble.left.and.bubble.right.fill" : "bubble.left.and.bubble.right",
                                        help: L("Commentaires"))
                        }
                        if model.miniAvailable {
                            playerButton("pip.enter", size: 21) { model.toggleMini() }
                                .help(L("Lecteur réduit"))
                        }
                        playerButton("arrow.up.left.and.arrow.down.right", size: 20) { model.toggleFullScreen() }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 44)
            .padding(.bottom, 20)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .top, endPoint: .bottom))
        }
    }

    private func playerButton(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button {
            action()
            model.pokeControls()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Panneaux

    /// Série du disque à laquelle appartient l'épisode en cours, s'il y en a une.
    private var currentSeries: LocalSeries? {
        guard let path = media.localPath else { return nil }
        return local.catalog.series.first { series in series.episodes.contains { $0.path == path } }
    }

    private func panelButton(_ panel: PlayerPanel, _ symbol: String, help: String) -> some View {
        Button {
            model.panel = model.panel == panel ? nil : panel
            model.pokeControls()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .scaleEffect(model.panel == panel ? 1.15 : 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .animation(.easeOut(duration: 0.12), value: model.panel)
    }

    @ViewBuilder
    private func panelView(_ panel: PlayerPanel) -> some View {
        Group {
            switch panel {
            case .tracks: tracksPanel
            case .episodes: if let series = currentSeries { EpisodesPanel(series: series, currentPath: media.localPath ?? "") }
            case .speed: speedPanel
            case .quality: qualityPanel
            case .ask: AskPanel(model: model)
            case .comments: CommentsPanel(model: model)
            }
        }
        .background(Color(white: 0.14).opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.22), lineWidth: 1))
        .shadow(color: .black.opacity(0.6), radius: 24, y: 10)
        // Un clic dans le panneau ne doit pas atteindre l'image, qui le fermerait.
        .onTapGesture {}
    }

    /// Audio et sous-titres côte à côte, la piste active cochée.
    private var tracksPanel: some View {
        HStack(alignment: .top, spacing: 0) {
            if model.audioChoices.count > 1 {
                PanelColumn(title: L("Audio")) {
                    ForEach(model.audioChoices) { choice in
                        PanelRow(label: choice.label, selected: model.audioChoice == choice.id) { model.select(audio: choice.id) }
                    }
                }
            }
            if !media.subtitles.isEmpty {
                PanelColumn(title: L("Sous-titres")) {
                    PanelRow(label: L("Désactivés"), selected: model.subtitle == nil) { model.select(subtitle: nil) }
                    ForEach(media.subtitles) { track in
                        PanelRow(label: track.label, selected: model.subtitle == track) { model.select(subtitle: track) }
                    }
                }
            }
        }
        .frame(maxHeight: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var speedPanel: some View {
        PanelColumn(title: L("Vitesse")) {
            ForEach([0.5, 0.75, 1, 1.25, 1.5, 2] as [Float], id: \.self) { value in
                PanelRow(label: value == 1 ? L("Normale") : "×\(String(format: "%g", value))", selected: model.rate == value) {
                    model.set(rate: value)
                }
            }
        }
    }

    private var qualityPanel: some View {
        PanelColumn(title: L("Qualité")) {
            ForEach([0, 1080, 720, 480, 360], id: \.self) { height in
                PanelRow(label: height == 0 ? L("Automatique") : "\(height)p", selected: model.maxHeight == height) {
                    model.set(maxHeight: height)
                }
            }
            if model.videoHeight > 0 {
                Text(L("Actuellement : {0}p", model.videoHeight))
                    .font(.system(size: 12)).foregroundStyle(Theme.faint)
                    .padding(.horizontal, 22).padding(.top, 6)
            }
        }
    }
}

/// Colonne titrée d'un panneau du lecteur.
struct PanelColumn<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, 10)
            // Le panneau épouse son contenu ; il ne défile que si la liste est trop longue.
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 0) { content }
                    .padding(.bottom, 14)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { content }
                        .padding(.bottom, 14)
                }
            }
        }
        .frame(minWidth: 200, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// Ligne cochable d'un panneau : blanche et cochée si active, atténuée sinon.
struct PanelRow: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .semibold))
                    .opacity(selected ? 1 : 0)
                    .frame(width: 16)
                Text(label)
                    .font(.system(size: 15, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 16)
            }
            .foregroundStyle(selected || hover ? Color.white : Color.white.opacity(0.62))
            .padding(.horizontal, 20)
            .padding(.vertical, 9)
            .background(Color.white.opacity(hover ? 0.08 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Liste des épisodes de la série en cours : l'épisode lu est déployé, un clic lance un autre épisode.
struct EpisodesPanel: View {
    let series: LocalSeries
    let currentPath: String
    @EnvironmentObject var state: AppState
    @EnvironmentObject var local: LocalLibrary
    @EnvironmentObject var artwork: ArtworkLibrary
    @State private var season: Int?

    private var currentSeason: Int { series.episodes.first { $0.path == currentPath }?.season ?? series.seasons.first ?? 1 }

    var body: some View {
        let shown = season ?? currentSeason
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(series.title).font(.system(size: 20, weight: .bold)).lineLimit(1)
                Spacer()
                if series.seasons.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(series.seasons, id: \.self) { number in
                            Button("S\(number)") { season = number }
                                .buttonStyle(.plain)
                                .font(.system(size: 13, weight: shown == number ? .bold : .regular))
                                .foregroundStyle(shown == number ? Color.white : Color.white.opacity(0.55))
                        }
                    }
                } else {
                    Text(L("Saison {0}", shown)).font(.system(size: 13)).foregroundStyle(Theme.dim)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 12)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(series.episodes(in: shown)) { episode in
                            EpisodePanelRow(episode: episode, current: episode.path == currentPath)
                                .id(episode.path)
                        }
                    }
                    .padding(.bottom, 10)
                }
                .onAppear { proxy.scrollTo(currentPath, anchor: .center) }
            }
        }
        .frame(width: 470)
        .frame(maxHeight: 460)
        // Ouvert depuis « Reprendre », la fiche n'a pas été vue : on charge ici titres et résumés.
        .task(id: "\(series.id)-\(shown)") { await artwork.loadSeason(shown, of: series) }
    }
}

struct EpisodePanelRow: View {
    let episode: LocalEpisode
    let current: Bool
    @EnvironmentObject var state: AppState
    @EnvironmentObject var local: LocalLibrary
    @EnvironmentObject var artwork: ArtworkLibrary
    @State private var hover = false
    @State private var duration: Double = 0

    /// Titre et résumé de l'épisode chez TMDB, quand la série y a été reconnue.
    private var art: EpisodeArt? {
        local.catalog.series.first { $0.episodes.contains(episode) }
            .flatMap { artwork.artwork(for: $0) }?.episode(season: episode.season, number: episode.number)
    }

    var body: some View {
        let position = local.position(for: episode.path)
        Button {
            guard !current else { return }
            Task { await state.playLocal(path: episode.path) }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Text("\(episode.number)").font(.system(size: 16, weight: .semibold).monospacedDigit()).frame(width: 26, alignment: .trailing)
                    Text(episode.title ?? art?.name ?? episode.label).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if state.localPreparing == episode.path { ProgressView().controlSize(.small) }
                    Spacer(minLength: 12)
                    // Trait de progression de l'épisode.
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.3)
                            Theme.accent.frame(width: geo.size.width * (position?.finished == true ? 1 : (position?.progress ?? 0)))
                        }
                    }
                    .frame(width: 70, height: 2)
                }
                if current {
                    HStack(alignment: .top, spacing: 14) {
                        Color.clear
                            .frame(width: 150, height: 84)
                            .overlay(LocalThumb(path: episode.path))
                            .overlay(Color.black.opacity(0.45))
                            .overlay {
                                Label(L("Lecture en cours"), systemImage: "waveform")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        VStack(alignment: .leading, spacing: 5) {
                            if duration > 0 {
                                Text(Fmt.longDuration(duration)).font(.system(size: 13)).foregroundStyle(.white.opacity(0.85))
                            }
                            Text("\(Fmt.bytes(episode.size)) · \(URL(fileURLWithPath: episode.path).pathExtension.uppercased())")
                                .font(.system(size: 12)).foregroundStyle(Theme.dim)
                            if let overview = art?.overview {
                                Text(overview).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.8))
                                    .lineLimit(4).multilineTextAlignment(.leading)
                            }
                        }
                    }
                    .padding(.leading, 40)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, current ? 16 : 13)
            .background(Color.white.opacity(current ? 0.06 : (hover ? 0.08 : 0)))
            .overlay { if current { Rectangle().stroke(Color.white.opacity(0.85), lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state.localPreparing != nil)
        .onHover { hover = $0 }
        .task(id: episode.path) { if current { duration = await MediaInspector.shared.probe(episode.path)?.duration ?? 0 } }
    }
}

/// Petite fenêtre flottante du lecteur réduit. Elle reste au-dessus des autres fenêtres, se déplace
/// par son bord supérieur, garde le format 16:9 et retient sa place d'une vidéo à la suivante.
@MainActor
final class MiniPanelController: NSObject, NSWindowDelegate {
    /// Dernier emplacement utilisé, pour rouvrir au même endroit (épisode suivant, nouvelle vidéo).
    private static var lastFrame: NSRect?
    private let panel: NSPanel

    init(model: PlayerModel) {
        let size = NSSize(width: 420, height: 236)
        let screen = (NSApp.keyWindow?.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = Self.lastFrame ?? NSRect(x: screen.maxX - size.width - 24, y: screen.minY + 24, width: size.width, height: size.height)
        panel = NSPanel(contentRect: frame, styleMask: [.titled, .resizable, .fullSizeContentView, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        super.init()
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentAspectRatio = NSSize(width: 16, height: 9)
        panel.minSize = NSSize(width: 260, height: 146)
        panel.backgroundColor = .black
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        // La petite fenêtre est rarement la fenêtre active : sans cela, le premier clic ne ferait que
        // lui donner le focus, et la barre de progression ne réagirait qu'au second.
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentView = FirstClickHostingView(rootView: MiniPlayerView(model: model).preferredColorScheme(.dark))
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    var window: NSWindow { panel }

    func close() {
        Self.lastFrame = panel.frame
        panel.delegate = nil
        panel.orderOut(nil)
        // Libère tout de suite la vue : son calque vidéo se débranche du lecteur.
        if let content = panel.contentView { Self.detach(content) }
        panel.contentView = nil
        panel.close()
    }

    private static func detach(_ view: NSView) {
        (view as? PlayerLayerView)?.playerLayer.player = nil
        view.subviews.forEach(detach)
    }

    func windowDidMove(_ notification: Notification) { Self.lastFrame = panel.frame }
    func windowDidResize(_ notification: Notification) { Self.lastFrame = panel.frame }
}

/// Vue d'accueil qui traite le clic dès le premier, même quand sa fenêtre n'est pas active.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Surface vidéo de la petite fenêtre : un second calque branché sur le même lecteur.
struct MiniSurface: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> PlayerLayerView { PlayerLayerView(player: player) }
    func updateNSView(_ view: PlayerLayerView, context: Context) {}
    static func dismantleNSView(_ view: PlayerLayerView, coordinator: ()) { view.playerLayer.player = nil }
}

/// Contenu du lecteur réduit : la vidéo, les sous-titres, et au survol des commandes minimales
/// avec une barre de progression cliquable.
struct MiniPlayerView: View {
    @ObservedObject var model: PlayerModel
    @State private var hover = false

    private var showControls: Bool { hover || !model.isPlaying || DebugDriver.forceMiniControls }

    var body: some View {
        ZStack {
            Color.black
            MiniSurface(player: model.player)

            if model.isBuffering, model.failed == nil {
                ProgressView().controlSize(.regular).allowsHitTesting(false)
            }

            if !model.caption.isEmpty {
                VStack {
                    Spacer()
                    Text(model.caption)
                        .font(.system(size: 13, weight: .medium))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 4))
                        .padding(.horizontal, 16)
                        .padding(.bottom, showControls ? 44 : 10)
                }
                .allowsHitTesting(false)
            }

            controls
                .opacity(showControls ? 1 : 0)
                .animation(.easeOut(duration: 0.18), value: showControls)
        }
        .onHover { hover = $0 }
        .ignoresSafeArea()
    }

    private var controls: some View {
        VStack(spacing: 0) {
            HStack {
                button("arrow.up.left.and.arrow.down.right", size: 13, help: L("Revenir au lecteur")) { model.closeMini() }
                Spacer()
                button("xmark", size: 13, help: L("Fermer la vidéo")) { model.onClose() }
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 18)
            .background(LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))

            Spacer(minLength: 0)
            HStack(spacing: 18) {
                button("gobackward.10", size: 19, help: L("Reculer de 10 secondes")) { model.seek(by: -10) }
                button(model.isPlaying ? "pause.fill" : "play.fill", size: 26, help: L("Lecture ou pause")) { model.togglePlay() }
                button("goforward.10", size: 19, help: L("Avancer de 10 secondes")) { model.seek(by: 10) }
            }
            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Text(Fmt.duration(model.time).isEmpty ? "0:00" : Fmt.duration(model.time))
                Scrubber(value: model.time, total: model.duration, thumb: 9) { model.seek(to: $0) }
                Text(Fmt.duration(model.duration))
            }
            .font(.system(size: 10.5).monospacedDigit())
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 12)
            .padding(.top, 14)
            .padding(.bottom, 6)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
        }
    }

    private func button(_ symbol: String, size: CGFloat, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(.white)
                .frame(width: size + 16, height: size + 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Haut-parleur seul au repos ; le curseur de volume se déploie au survol.
struct VolumeControl: View {
    @ObservedObject var model: PlayerModel
    @State private var hover = false

    var body: some View {
        HStack(spacing: 6) {
            Button {
                model.volume = model.volume == 0 ? 1 : 0
                model.pokeControls()
            } label: {
                Image(systemName: model.volume == 0 ? "speaker.slash" : (model.volume < 0.5 ? "speaker.wave.1" : "speaker.wave.2"))
                    .font(.system(size: 23, weight: .regular))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if hover {
                Scrubber(value: Double(model.volume), total: 1, tint: .white, thumb: 9) { model.volume = Float($0) }
                    .frame(width: 70)
                    .transition(.opacity)
            }
        }
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

/// Barre de progression cliquable et glissable.
struct Scrubber: View {
    let value: Double
    let total: Double
    /// Épaisseur du rail ; la partie lue est un point plus épaisse, pour rester lisible sur un rail très fin.
    var height: CGFloat = 1
    var tint: Color = Theme.accent
    var thumb: CGFloat = 10
    /// Curseur rond visible en permanence (barre de progression) ou seulement au survol (volume).
    var showsThumb = true
    /// Débuts de chapitres (0 à 1), marqués par une encoche dans le rail.
    var marks: [Double] = []
    /// Passages qui seront sautés (0 à 1), teintés sur le rail.
    var ranges: [ClosedRange<Double>] = []
    /// Appelé avec la position survolée (0 à 1), ou nul quand le pointeur quitte la barre.
    var onHover: ((Double?) -> Void)? = nil
    let onSeek: (Double) -> Void
    @State private var hover = false
    @State private var dragValue: Double?

    var body: some View {
        GeometryReader { geo in
            let fraction = total > 0 ? min(1, max(0, (dragValue ?? value) / total)) : 0
            let active = hover || dragValue != nil
            let size = active ? thumb + 3 : thumb
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white.opacity(0.45)).frame(height: height)
                Rectangle().fill(tint).frame(width: geo.size.width * fraction, height: height + 1)
                ForEach(ranges, id: \.self) { range in
                    let low = min(max(range.lowerBound, 0), 1), high = min(max(range.upperBound, 0), 1)
                    Rectangle().fill(Theme.skip)
                        .frame(width: max(geo.size.width * (high - low), 3), height: height + 2)
                        .offset(x: geo.size.width * low)
                }
                ForEach(marks, id: \.self) { mark in
                    Rectangle().fill(Color.black).frame(width: 3, height: height + 5)
                        .overlay(Rectangle().fill(Color.white.opacity(0.9)).frame(width: 1))
                        .offset(x: geo.size.width * min(max(mark, 0), 1) - 1.5)
                }
                Circle()
                    .fill(tint)
                    .frame(width: size, height: size)
                    .offset(x: min(max(geo.size.width * fraction - size / 2, 0), geo.size.width - size))
                    .opacity(showsThumb || active ? 1 : 0)
            }
            .frame(maxHeight: .infinity)
            // Zone de clic bien plus haute que le trait : il reste facile à attraper.
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        dragValue = min(1, max(0, gesture.location.x / geo.size.width)) * total
                    }
                    .onEnded { _ in
                        if let dragValue { onSeek(dragValue) }
                        dragValue = nil
                    }
            )
            .onHover { hover = $0 }
            .onContinuousHover { phase in
                guard let onHover else { return }
                switch phase {
                case .active(let point): onHover(min(1, max(0, point.x / max(geo.size.width, 1))))
                case .ended: onHover(nil)
                }
            }
            .animation(.easeOut(duration: 0.12), value: active)
        }
        .frame(height: 18)
    }
}
