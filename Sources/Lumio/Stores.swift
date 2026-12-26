import SwiftUI
import AVFoundation
import Combine

// MARK: - Bibliothèque hors ligne

@MainActor
final class Library: ObservableObject {
    @Published private(set) var items: [LibraryItem] = []
    private let file = Paths.support.appendingPathComponent("library.json")

    init() {
        guard let data = try? Data(contentsOf: file),
              let decoded = try? JSONDecoder().decode([LibraryItem].self, from: data) else { return }
        // Un fichier supprimé à la main dans le Finder disparaît de la bibliothèque.
        items = decoded.filter { FileManager.default.fileExists(atPath: $0.mediaURL.path) }
    }

    private func save() {
        // Sous le pilote de test, la bibliothèque réelle n'est jamais réécrite.
        guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: file, options: .atomic)
    }

    func add(_ item: LibraryItem) {
        items.insert(item, at: 0)
        save()
    }

    /// La vidéo entière, si elle a été téléchargée : un simple passage ne la remplace pas.
    func item(forVideo id: String) -> LibraryItem? {
        items.first { $0.videoID == id && $0.clip == nil }
    }

    /// L'élément produit par un téléchargement, passage compris.
    func item(inFolder path: String) -> LibraryItem? {
        items.first { $0.folder == path }
    }

    func updatePosition(_ id: UUID, position: Double) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let duration = items[index].duration ?? 0
        let finished = duration > 0 && position > duration * 0.96
        items[index].position = finished ? 0 : position
        // La position repart de zéro en fin de vidéo : ce marqueur garde la trace qu'elle a été vue.
        if finished { items[index].watched = true }
        items[index].lastPlayedAt = Date()
        save()
    }

    /// Téléchargements vus jusqu'au bout.
    var watchedItems: [LibraryItem] { items.filter { $0.watched == true } }

    /// Ce qu'il faut pour annuler une suppression : l'entrée, sa place, et où le dossier est parti.
    struct Removed {
        let item: LibraryItem
        let index: Int
        let trashed: URL?
    }

    /// Met le dossier à la corbeille (récupérable) et retire l'entrée.
    @discardableResult
    func remove(_ item: LibraryItem) -> Removed? {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return nil }
        var trashed: NSURL?
        try? FileManager.default.trashItem(at: item.folderURL, resultingItemURL: &trashed)
        items.remove(at: index)
        save()
        return Removed(item: item, index: index, trashed: trashed as URL?)
    }

    /// Annule une suppression : le dossier quitte la corbeille et l'entrée reprend sa place.
    func restore(_ removed: Removed) {
        guard !items.contains(where: { $0.id == removed.item.id }) else { return }
        if let trashed = removed.trashed, !FileManager.default.fileExists(atPath: removed.item.folderURL.path) {
            try? FileManager.default.moveItem(at: trashed, to: removed.item.folderURL)
        }
        guard FileManager.default.fileExists(atPath: removed.item.mediaURL.path) else { return }
        items.insert(removed.item, at: min(removed.index, items.count))
        save()
    }

    var continueWatching: [LibraryItem] {
        items.filter { $0.progress != nil }
            .sorted { ($0.lastPlayedAt ?? .distantPast) > ($1.lastPlayedAt ?? .distantPast) }
    }

    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
}

// MARK: - Historique de lecture en streaming

struct HistoryEntry: Codable, Identifiable, Hashable {
    var video: VideoSummary
    var position: Double
    var date: Date
    var id: String { video.id }

    var progress: Double? {
        guard let duration = video.duration, duration > 0, position > 5 else { return nil }
        return min(1, position / duration)
    }
}

/// Ce qui a été regardé sans téléchargement : sert à reprendre la lecture. Reste sur ce Mac.
@MainActor
final class WatchHistory: ObservableObject {
    @Published private(set) var entries: [HistoryEntry] = []
    /// Vidéos vues jusqu'au bout. Tenu à part de l'historique, qui ne garde que les cent dernières.
    @Published private(set) var watched: Set<String> = []
    private let file = Paths.support.appendingPathComponent("history.json")
    private let watchedFile = Paths.support.appendingPathComponent("watched.json")

    init() {
        if let data = try? Data(contentsOf: watchedFile), let decoded = try? JSONDecoder().decode([String].self, from: data) {
            watched = Set(decoded)
        }
        guard let data = try? Data(contentsOf: file),
              let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data) else { return }
        entries = decoded
    }

    func setWatched(_ videoID: String, _ value: Bool) {
        guard watched.contains(videoID) != value else { return }
        if value { watched.insert(videoID) } else { watched.remove(videoID) }
        guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
        if let data = try? JSONEncoder().encode(watched.sorted()) { try? data.write(to: watchedFile, options: .atomic) }
    }

    private func save() {
        // Sous le pilote de test, rien n'est écrit dans l'historique réel de l'utilisateur.
        guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
        if let data = try? JSONEncoder().encode(entries) { try? data.write(to: file, options: .atomic) }
    }

    func entry(for videoID: String) -> HistoryEntry? {
        entries.first { $0.video.id == videoID }
    }

    func record(_ video: VideoSummary, position: Double, duration: Double) {
        var video = video
        if video.duration == nil, duration > 0 { video.duration = duration }
        let total = video.duration ?? 0
        // Une vidéo vue jusqu'au bout repart du début la fois suivante.
        let finished = total > 0 && position > total * 0.96
        let kept = finished ? 0 : position
        if finished { setWatched(video.id, true) }
        entries.removeAll { $0.video.id == video.id }
        entries.insert(HistoryEntry(video: video, position: kept, date: Date()), at: 0)
        entries = Array(entries.prefix(100))
        save()
    }

    func clear() {
        entries = []
        save()
        for id in watched { setWatched(id, false) }
    }
}

// MARK: - Téléchargements

@MainActor
final class DownloadJob: ObservableObject, Identifiable {
    enum State: Equatable { case queued, running, finishing, done, failed(String), cancelled }

    let id = UUID()
    let video: VideoSummary
    let summaryText: String
    let options: DownloadOptions
    let expectedBytes: Int64?
    let folder: URL

    @Published var state: State = .queued
    @Published var fraction: Double = 0
    @Published var speed: Double?
    @Published var eta: Double?
    @Published var stage = L("En attente")

    fileprivate var process: Process?
    fileprivate var completedBytes: Double = 0
    fileprivate var lastDownloaded: Double = 0
    fileprivate var lastTotal: Double = 0
    fileprivate var mediaPath: String?
    fileprivate var warnings: [String] = []

    init(video: VideoSummary, summaryText: String, options: DownloadOptions, expectedBytes: Int64?) {
        self.video = video
        self.summaryText = summaryText
        self.options = options
        self.expectedBytes = expectedBytes
        folder = Paths.downloads.appendingPathComponent("\(video.id)-\(UUID().uuidString.prefix(6))", isDirectory: true)
    }

    var isActive: Bool { state == .queued || state == .running || state == .finishing }

    fileprivate func handle(line: String) {
        if line.hasPrefix("PROG|") {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { Double($0) }
            guard parts.count >= 6, let downloaded = parts[1] else { return }
            let total = parts[2] ?? parts[3] ?? 0
            // Vidéo puis audio sont deux fichiers successifs : le compteur repart de zéro.
            if downloaded < lastDownloaded || (total != lastTotal && lastTotal > 0 && downloaded < lastTotal * 0.5) {
                completedBytes += lastTotal
            }
            lastDownloaded = downloaded
            lastTotal = total
            let done = completedBytes + downloaded
            let whole = max(Double(expectedBytes ?? 0), completedBytes + total, 1)
            fraction = min(0.99, done / whole)
            speed = parts[4]
            eta = parts[5]
            stage = L("Téléchargement")
        } else if line.hasPrefix("PP|") {
            let parts = line.split(separator: "|").map(String.init)
            guard parts.count >= 3, parts[2] == "started" else { return }
            let names: [String: String] = [
                "Merger": L("Assemblage vidéo et audio"),
                "ExtractAudio": L("Extraction audio"),
                "EmbedSubtitle": L("Intégration des sous-titres"),
                "EmbedThumbnail": L("Intégration de la miniature"),
                "Metadata": L("Écriture des métadonnées"),
                "SponsorBlock": L("Analyse des segments sponsorisés"),
                "ModifyChapters": L("Retrait des segments sponsorisés"),
                "SubtitlesConvertor": L("Conversion des sous-titres"),
            ]
            if let name = names[parts[1]] {
                stage = name
                if parts[1] != "SubtitlesConvertor" { state = .finishing; speed = nil; eta = nil }
            }
        } else if line.hasPrefix("FILE|") {
            mediaPath = String(line.dropFirst(5))
        } else if line.hasPrefix("WARNING:"), line.contains("subtitle") {
            warnings.append(line)
        }
    }
}

@MainActor
final class DownloadManager: ObservableObject {
    @Published private(set) var jobs: [DownloadJob] = []
    private let library: Library
    private let maxConcurrent = 2
    /// Vrai pendant une mise à jour du moteur : aucun téléchargement ne démarre.
    var engineBusy = false

    /// Relance la file, par exemple après une mise à jour du moteur.
    func resume() { pump() }

    init(library: Library) { self.library = library }

    var activeCount: Int { jobs.filter(\.isActive).count }

    func job(forVideo id: String) -> DownloadJob? {
        jobs.first { $0.video.id == id && $0.isActive }
    }

    func enqueue(video: VideoSummary, detail: VideoDetail, options: DownloadOptions) {
        let job = DownloadJob(
            video: detail.summary,
            summaryText: detail.description,
            options: options,
            expectedBytes: detail.estimatedDownload(options)
        )
        jobs.insert(job, at: 0)
        pump()
    }

    func cancel(_ job: DownloadJob) {
        guard job.isActive else { return }
        job.state = .cancelled
        job.stage = L("Annulé")
        // Le dossier est supprimé par run() une fois le processus réellement arrêté.
        job.process?.terminate()
        pump()
    }

    func clearFinished() {
        jobs.removeAll { !$0.isActive }
    }

    private func pump() {
        let running = jobs.filter { $0.state == .running || $0.state == .finishing }.count
        if engineBusy {
            for job in jobs where job.state == .queued { job.stage = L("En attente de la mise à jour du moteur") }
            objectWillChange.send()
            return
        }
        guard running < maxConcurrent, let next = jobs.last(where: { $0.state == .queued }) else {
            objectWillChange.send()
            return
        }
        next.state = .running
        next.stage = L("Préparation")
        Task { await run(next) }
        pump()
    }

    private func run(_ job: DownloadJob) async {
        try? FileManager.default.createDirectory(at: job.folder, withIntermediateDirectories: true)
        var args = [
            "--newline", "--progress", "--no-playlist", "--ignore-errors",
            "--progress-template",
            "download:PROG|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s",
            "--progress-template", "postprocess:PP|%(progress.postprocessor)s|%(progress.status)s",
            "--print", "after_move:FILE|%(filepath)s", "--no-simulate",
            "--write-thumbnail", "--convert-thumbnails", "jpg",
            "-P", job.folder.path, "-o", "%(title).100B [%(id)s].%(ext)s",
        ]
        args += job.options.arguments()
        args.append(job.video.url)

        let result: ProcResult
        do {
            result = try await Engine.run(
                args,
                onLine: { line in DispatchQueue.main.async { job.handle(line: line) } },
                register: { process in DispatchQueue.main.async {
                    job.process = process
                    if job.state == .cancelled { process.terminate() }
                } }
            )
        } catch {
            job.state = .failed(error.localizedDescription)
            pump()
            return
        }
        // Laisse passer les dernières lignes déjà postées sur le fil principal.
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        guard job.state != .cancelled else {
            try? FileManager.default.removeItem(at: job.folder)
            return
        }

        guard let path = job.mediaPath, FileManager.default.fileExists(atPath: path) else {
            job.state = .failed(Engine.lastError(result.err))
            job.stage = L("Échec")
            try? FileManager.default.removeItem(at: job.folder)
            pump()
            return
        }
        await retryMissingSubtitles(job)
        guard job.state != .cancelled else {
            try? FileManager.default.removeItem(at: job.folder)
            return
        }
        let item = await makeItem(job: job, mediaPath: path)
        library.add(item)
        job.fraction = 1
        job.state = .done
        let missing = missingSubtitles(job).count
        job.stage = missing > 0 ? L("Terminé — {0} sous-titre(s) refusé(s) par YouTube", missing) : L("Terminé")
        pump()
    }

    private func subtitleCodes(in folder: URL) -> Set<String> {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return Set(files.filter { $0.hasSuffix(".vtt") }.compactMap { $0.dropLast(4).split(separator: ".").last.map(String.init) })
    }

    private func missingSubtitles(_ job: DownloadJob) -> [SubTrack] {
        let present = subtitleCodes(in: job.folder)
        return job.options.subtitles.filter { !present.contains($0.code) }
    }

    /// YouTube limite le débit des sous-titres (HTTP 429) de façon intermittente :
    /// on retente les pistes manquantes, seules, après une pause.
    private func retryMissingSubtitles(_ job: DownloadJob) async {
        for delay in [6.0, 20.0] {
            let missing = missingSubtitles(job)
            guard !missing.isEmpty, job.state != .cancelled else { return }
            job.state = .finishing
            job.stage = L("Nouvel essai pour {0} sous-titre(s)…", missing.count)
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            var args = ["--skip-download", "--no-playlist", "--ignore-errors"]
            if missing.contains(where: { !$0.auto }) { args.append("--write-subs") }
            if missing.contains(where: { $0.auto }) { args.append("--write-auto-subs") }
            args += [
                "--sub-langs", missing.map(\.code).sorted().joined(separator: ","),
                "--sub-format", "vtt/best", "--convert-subs", "vtt", "--sleep-subtitles", "3",
                "-P", job.folder.path, "-o", "%(title).100B [%(id)s].%(ext)s", job.video.url,
            ]
            _ = try? await Engine.run(args, register: { process in DispatchQueue.main.async { job.process = process } })
        }
    }

    private func makeItem(job: DownloadJob, mediaPath: String) async -> LibraryItem {
        let media = URL(fileURLWithPath: mediaPath)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: job.folder.path)) ?? []
        let subtitles = files.filter { $0.hasSuffix(".vtt") }.sorted().map { name -> LocalSubtitle in
            let code = name.dropLast(4).split(separator: ".").last.map(String.init) ?? "?"
            return LocalSubtitle(code: code, file: name)
        }
        let size = ((try? FileManager.default.attributesOfItem(atPath: mediaPath))?[.size] as? NSNumber)?.int64Value ?? 0
        let asset = AVURLAsset(url: media)
        var playable = (try? await asset.load(.isPlayable)) ?? false
        if playable, job.options.kind == .video {
            // isPlayable peut être vrai pour un conteneur lisible dont le codec vidéo ne l'est pas.
            let tracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
            if let track = tracks.first {
                playable = (try? await track.load(.isPlayable)) ?? false
            } else {
                playable = false
            }
        }
        return LibraryItem(
            id: UUID(),
            videoID: job.video.id,
            title: job.options.clipLabel.map { "\(job.video.title) (\($0))" } ?? job.video.title,
            channel: job.video.channel,
            duration: job.options.clip.map { $0.upperBound - $0.lowerBound } ?? job.video.duration,
            summaryText: String(job.summaryText.prefix(600)),
            folder: job.folder.path,
            mediaFile: media.lastPathComponent,
            thumbFile: files.first { $0.hasSuffix(".jpg") },
            subtitles: subtitles,
            kind: job.options.kind,
            quality: job.options.qualityLabel,
            size: size,
            addedAt: Date(),
            playable: playable,
            clip: job.options.clipLabel
        )
    }
}

// MARK: - État de l'application

@MainActor
final class AppState: ObservableObject {
    enum Tab: Hashable { case home, subscriptions, categories, local, search, library, downloads, settings }

    @Published var tab: Tab = .home
    @Published var rows: [HomeRow] = []
    @Published var featured: VideoSummary?
    /// Pourquoi cette vidéo est à la une (« Nouveau chez … »), quand le choix est personnel.
    @Published var featuredReason: String?
    @Published var loadingHome = false
    @Published var homeError: String?

    @Published var query = ""
    @Published var results: [VideoSummary] = []
    @Published var searching = false
    @Published var searchError: String?
    @Published var searchedQuery = ""
    /// Ce que Claude a compris de la dernière recherche en langage naturel ; nul pour une recherche classique.
    @Published var smartSearch: SmartQuery?
    @Published var smartNote: String?

    @Published var detail: VideoSummary?
    @Published var playing: PlayableMedia? {
        didSet { if playing != nil { HoverPreview.shared.stopAll() } }
    }

    // Navigation : pages précédentes et suivantes, palette de commandes, message bref.
    @Published var canGoBack = false
    @Published var canGoForward = false
    var backStack: [Route] = []
    var forwardStack: [Route] = []
    var settledRoute = Route()
    var restoringRoute = false
    var routeWatch: AnyCancellable?
    @Published var paletteOpen = false
    /// Panneau « Télécommande » (QR code) affiché par-dessus la page.
    @Published var remotePanelOpen = false
    @Published var toast: Toast?
    /// Incrémenté pour demander le focus du champ de recherche.
    @Published var searchFocusRequest = 0
    /// Visuels des chaînes (avatar, bannière), par identifiant de page.
    @Published var channelArt: [String: ChannelArt] = [:]
    /// Ordre et masquage des rangées de l'accueil, choisis par l'utilisateur.
    @Published var homeOrder: [String] = UserDefaults.standard.stringArray(forKey: "homeOrder") ?? [] {
        didSet { if ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil { UserDefaults.standard.set(homeOrder, forKey: "homeOrder") } }
    }
    @Published var homeHidden: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "homeHidden") ?? []) {
        didSet { if ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil { UserDefaults.standard.set(homeHidden.sorted(), forKey: "homeHidden") } }
    }
    @Published var editingHome = false
    /// Vrai quand la vidéo joue dans la petite fenêtre flottante : le lecteur reste vivant mais invisible,
    /// et la fenêtre principale redevient utilisable.
    @Published var playerMinimized = false
    /// Le prochain lecteur ouvert doit repasser en mode réduit (enchaînement d'épisodes en mode réduit).
    var pendingMini = false
    /// Identifiant de la vidéo dont le flux est en cours de préparation.
    @Published var streamLoading: String?
    @Published var streamError: String?
    /// Série du disque dont la page est ouverte.
    @Published var localSeries: LocalSeries?
    /// Film du disque dont la fiche est ouverte.
    @Published var localMovie: LocalMovie?
    /// Chemin du fichier local en cours de préparation à la lecture.
    @Published var localPreparing: String?
    private var localProcess: Process?
    private var localCancelled = false

    @Published var engine = EngineInfo()
    @Published var engineChecked = false
    @Published var engineBusy = false
    @Published var engineLog = ""
    @Published var engineAutoUpdate = UserDefaults.standard.object(forKey: "engineAutoUpdate") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(engineAutoUpdate, forKey: "engineAutoUpdate")
            if engineAutoUpdate { Task { await autoUpdateEngineIfDue() } }
        }
    }
    @Published var engineLastCheck: Date? = {
        let stamp = UserDefaults.standard.double(forKey: "engineLastCheck")
        return stamp > 0 ? Date(timeIntervalSince1970: stamp) : nil
    }() {
        didSet { UserDefaults.standard.set(engineLastCheck?.timeIntervalSince1970 ?? 0, forKey: "engineLastCheck") }
    }

    @Published var category: Category?
    @Published var categoryRows: [String: [HomeRow]] = [:]
    @Published var categoryLoading: Set<String> = []
    /// Erreur de chargement par catégorie (clé : identifiant), pour ne pas l'afficher sur une autre.
    @Published var categoryErrors: [String: String] = [:]

    @Published var aiRows: [HomeRow] = []
    @Published var aiBusy = false
    @Published var aiError: String?
    @Published var aiEnabled = UserDefaults.standard.bool(forKey: "aiEnabled") {
        didSet {
            UserDefaults.standard.set(aiEnabled, forKey: "aiEnabled")
            if aiEnabled, ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil {
                Task { await refreshSuggestions(force: false) }
            }
        }
    }

    let library: Library
    let downloads: DownloadManager
    let history = WatchHistory()
    let local = LocalLibrary()
    let watchLater = WatchLater()
    let queue = PlayQueue()
    /// Panneau de la file d'attente, ouvert par-dessus la page.
    @Published var queueOpen = false
    let subscriptions = Subscriptions()
    let artwork = ArtworkLibrary()
    /// Chaînes proches d'une chaîne, par identifiant de chaîne.
    @Published var similarChannels: [String: [ChannelHit]] = [:]
    @Published var similarLoading = Set<String>()
    @Published var similarErrors: [String: String] = [:]
    /// Catégorie d'abonnements affichée : vide pour toutes, « none » pour les chaînes hors catégorie, sinon son identifiant.
    @Published var subscriptionGroup = ""
    @Published var organizing = false
    /// Chaînes à découvrir d'après les abonnements.
    @Published var discoverChannels: [ChannelHit] = []
    /// Dernières vidéos des chaînes proches des abonnements, pour l'accueil.
    @Published var similarVideos: [VideoSummary] = []
    @Published var discoverBusy = false
    @Published var discoverError: String?
    private let aiCacheFile = Paths.support.appendingPathComponent("suggestions.json")
    private var detailCache: [String: VideoDetail] = [:]
    private var detailTasks: [String: Task<VideoDetail, Error>] = [:]
    private var detailProcesses: [String: Process] = [:]
    private var artLoading: Set<String> = []
    private var channelArtDates: [String: Date] = [:]
    private var searchToken = 0
    private let homeCache = Paths.support.appendingPathComponent("home.json")

    /// Rangées d'une installation neuve, dans la langue de l'interface. Celles que l'utilisateur
    /// a enregistrées dans les réglages ne sont jamais réécrites.
    static let defaultRows = Lang.isFrench ? """
    Documentaires à couper le souffle | documentaire nature 4k
    Science et espace | documentaire espace univers
    Concerts et sessions live | concert live complet
    Bandes-annonces | bande annonce officielle vf
    Tech et gadgets | test high-tech
    En cuisine | recette de chef
    Évasion | voyage 4k drone
    """ : """
    Breathtaking documentaries | nature documentary 4k
    Science and space | space universe documentary
    Concerts and live sessions | full live concert
    Trailers | official trailer
    Tech and gadgets | tech review
    In the kitchen | chef recipe
    Getaways | travel 4k drone
    """

    init() {
        let library = Library()
        self.library = library
        downloads = DownloadManager(library: library)
        loadCachedHome()
        loadCachedChannelArt()
        Task {
            await refreshEngine()
            // Sans moteur, l'accueil ne peut pas charger : on l'installe d'abord. Sinon la
            // vérification passe après, en arrière-plan.
            if engine.path == nil { await autoUpdateEngineIfDue() }
            await loadHome(force: false)
            await autoUpdateEngineIfDue()
            // Sous le pilote de test, pas d'appel automatique : il serait facturé sur la clé de l'utilisateur.
            await subscriptions.refresh(force: false)
            await loadSimilarVideos(force: false)
            // Sous le pilote de test, aucun appel automatique à un service qui demande une clé.
            if ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil { await refreshArtwork() }
            if ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil {
                await refreshSuggestions(force: false)
            }
        }
        scheduleEngineChecks()
        scheduleSubscriptionChecks()
        loadCachedSuggestions()
        loadCachedSimilarVideos()
        // Une fois l'accueil, les abonnements et les suggestions relus du disque.
        if !rows.isEmpty { pickFeatured() }
        startRouteTracking()
        KeyRouter.shared.install(self)
        RemoteControl.shared.install(self)
        DebugDriver.startIfRequested(self)
    }

    // MARK: Moteur

    func refreshEngine() async {
        engine = await Engine.info()
        engineChecked = true
    }

    func updateEngine() {
        Task { await runEngineUpdate() }
    }

    /// Installe ou met à jour la copie privée de yt-dlp. Les téléchargements en attente
    /// patientent pendant l'opération, pour ne pas lancer un moteur en cours de remplacement.
    @discardableResult
    func runEngineUpdate() async -> Bool {
        guard !engineBusy else { return false }
        engineBusy = true
        downloads.engineBusy = true
        engineLog = L("Préparation…")
        let before = engine.managed ? engine.version : nil
        var succeeded = false
        do {
            try await Engine.installOrUpdate { line in
                DispatchQueue.main.async { if self.engineBusy { self.engineLog = line } }
            }
            await refreshEngine()
            engineLastCheck = Date()
            let version = engine.version ?? "?"
            engineLog = before == nil || before == engine.version
                ? L("Moteur à jour ({0})", version)
                : L("Moteur mis à jour : {0} → {1}", before ?? "?", version)
            succeeded = true
        } catch {
            engineLog = L("Échec de la mise à jour : {0}", error.localizedDescription)
        }
        engineBusy = false
        downloads.engineBusy = false
        downloads.resume()
        if succeeded, rows.isEmpty { await loadHome(force: true) }
        return succeeded
    }

    /// Vérification quotidienne, silencieuse, quand aucun téléchargement n'est en cours.
    /// Sans copie privée du moteur, elle l'installe : YouTube refuse vite les versions anciennes.
    func autoUpdateEngineIfDue() async {
        guard engineAutoUpdate, engineChecked, !engineBusy, downloads.activeCount == 0 else { return }
        let due = engineLastCheck.map { Date().timeIntervalSince($0) > 24 * 3600 } ?? true
        guard due || !engine.managed else { return }
        await runEngineUpdate()
    }

    private func scheduleEngineChecks() {
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 6 * 3600 * 1_000_000_000)
                await autoUpdateEngineIfDue()
            }
        }
    }

    /// Tant que l'app est ouverte, le fil des abonnements est relu toutes les deux heures : les pastilles
    /// du menu apparaissent sans qu'il faille ouvrir l'onglet.
    private func scheduleSubscriptionChecks() {
        Task { [weak self] in
            while true {
                try? await Task.sleep(nanoseconds: 2 * 3600 * 1_000_000_000)
                guard let self else { return }
                await self.subscriptions.refresh(force: true)
                await self.loadSimilarVideos(force: false)
            }
        }
    }

    // MARK: Accueil

    private struct HomeCache: Codable {
        let date: Date
        let config: String
        let rows: [HomeRow]
    }

    var rowsConfig: String {
        UserDefaults.standard.string(forKey: "homeRows") ?? Self.defaultRows
    }

    private func configuredRows() -> [(title: String, query: String, searched: Bool)] {
        var list: [(String, String, Bool)] = []
        if let last = recentSearches.first {
            list.append((L("Parce que vous avez cherché « {0} »", last), last, true))
        }
        for line in rowsConfig.split(separator: "\n") {
            let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let title = parts.first, !title.isEmpty else { continue }
            list.append((title, parts.count > 1 && !parts[1].isEmpty ? parts[1] : title, false))
        }
        return list
    }

    private func loadCachedHome() {
        guard let data = try? Data(contentsOf: homeCache),
              let cache = try? JSONDecoder().decode(HomeCache.self, from: data) else { return }
        rows = cache.rows
    }

    /// Choisit la vidéo « À la une » d'après ce que vous regardez, sans rien demander au réseau.
    /// Chaque vidéo pas encore vue reçoit une note : chaîne suivie, chaîne souvent regardée,
    /// suggestion tirée de votre historique, recherche récente. Le tirage se fait parmi les mieux
    /// notées, pour que l'accueil varie d'une ouverture à l'autre. Sans rien de personnel à proposer,
    /// on retombe sur la première rangée de l'accueil.
    private func pickFeatured() {
        struct Candidate { let video: VideoSummary; var score: Double; var reason: String }
        func channelKey(_ video: VideoSummary) -> String? { video.channelID ?? video.channel?.lowercased() }

        // Ce que vous regardez : les chaînes de l'historique et de la bibliothèque, les plus récentes d'abord.
        var affinity: [String: Double] = [:]
        for (index, entry) in history.entries.sorted(by: { $0.date > $1.date }).prefix(60).enumerated() {
            guard let key = channelKey(entry.video) else { continue }
            affinity[key, default: 0] += index < 15 ? 1.5 : 1
        }
        for item in library.items {
            guard let key = item.channel?.lowercased() else { continue }
            affinity[key, default: 0] += 0.5
        }
        let seen = history.watched.union(history.entries.map(\.video.id)).union(library.items.map(\.videoID))

        var pool: [String: Candidate] = [:]
        func add(_ videos: [VideoSummary], base: Double, reason: (VideoSummary) -> String) {
            for video in videos where !seen.contains(video.id) {
                // Un bandeau met en avant une vraie vidéo, pas un format court.
                if let duration = video.duration, duration < 180 { continue }
                var score = base
                var why = reason(video)
                let watched = [video.channelID, video.channel?.lowercased()].compactMap { $0 }.compactMap { affinity[$0] }.max() ?? 0
                if watched > 0 {
                    score += min(watched, 6)
                    if base < 3, let channel = video.channel { why = L("Parce que vous regardez {0}", channel) }
                }
                if let existing = pool[video.id], existing.score >= score { continue }
                pool[video.id] = Candidate(video: video, score: score, reason: why)
            }
        }
        let now = Date().timeIntervalSince1970
        let fresh = subscriptions.feed.filter { $0.publishedAt.map { now - $0 < 14 * 86400 } ?? true }
        add(fresh, base: 4) { $0.channel.map { L("Nouveau chez {0}", $0) } ?? L("Nouveau chez vos abonnements") }
        add(aiRows.flatMap(\.items), base: 2.5) { _ in L("Suggéré d'après ce que vous regardez") }
        if aiEnabled { add(similarVideos, base: 2) { _ in L("Proche de vos abonnements") } }
        for row in rows {
            let searched = row.fromSearch
            add(row.items, base: searched ? 1.5 : 0) { _ in searched ? row.title : "" }
        }

        let ranked = pool.values.filter { $0.score > 0 }.sorted { $0.score > $1.score }
        if let best = ranked.first {
            // Parmi celles qui se valent à peu près, une au hasard, mais pas la même que la fois d'avant.
            var top = ranked.prefix(8).filter { $0.score >= best.score - 2.5 }
            if top.count > 1 { top.removeAll { $0.video.id == featured?.id } }
            if let pick = top.randomElement() {
                featured = pick.video
                featuredReason = pick.reason.isEmpty ? nil : pick.reason
                return
            }
        }
        featuredReason = nil
        featured = rows.first(where: { !$0.fromSearch })?.items.prefix(6).randomElement()
            ?? rows.first?.items.first
    }

    func loadHome(force: Bool) async {
        guard !loadingHome else { return }
        if !force,
           let data = try? Data(contentsOf: homeCache),
           let cache = try? JSONDecoder().decode(HomeCache.self, from: data),
           cache.config == rowsConfig, Date().timeIntervalSince(cache.date) < 4 * 3600, !cache.rows.isEmpty {
            return
        }
        guard engine.path != nil else { return }
        loadingHome = true
        homeError = nil
        let wanted = configuredRows()
        var loaded: [Int: HomeRow] = [:]
        var firstError: String?
        // Trois recherches de front : assez rapide sans bousculer YouTube.
        for chunk in stride(from: 0, to: wanted.count, by: 3) {
            await withTaskGroup(of: (Int, HomeRow?, String?).self) { group in
                for index in chunk..<min(chunk + 3, wanted.count) {
                    let (title, query, searched) = wanted[index]
                    group.addTask {
                        do {
                            let items = try await Engine.search(query, limit: 18)
                            return (index, HomeRow(title: title, query: query, items: items, searched: searched), nil)
                        } catch {
                            return (index, nil, error.localizedDescription)
                        }
                    }
                }
                for await (index, row, error) in group {
                    if let row, !row.items.isEmpty { loaded[index] = row }
                    if let error, firstError == nil { firstError = error }
                }
            }
            let ordered = loaded.keys.sorted().compactMap { loaded[$0] }
            if !ordered.isEmpty {
                rows = ordered
                if featured == nil || force { pickFeatured() }
            }
        }
        loadingHome = false
        if loaded.isEmpty {
            homeError = firstError ?? L("Aucun résultat")
        } else if let data = try? JSONEncoder().encode(HomeCache(date: Date(), config: rowsConfig, rows: rows)) {
            try? data.write(to: homeCache, options: .atomic)
        }
    }

    // MARK: Lecture sans téléchargement

    /// Lit une vidéo en streaming. Si elle est déjà dans la bibliothèque, on lit le fichier local.
    /// Renvoie vrai si la lecture a bien démarré.
    @discardableResult
    func watch(_ video: VideoSummary) async -> Bool {
        if let owned = library.item(forVideo: video.id), owned.playable {
            queue.remove(video.id)
            play(owned)
            return true
        }
        guard streamLoading == nil else { return false }
        streamLoading = video.id
        streamError = nil
        defer { streamLoading = nil }
        do {
            let loaded = try await loadDetail(video)
            guard let raw = loaded.streamURL, let url = URL(string: raw) else {
                streamError = L("YouTube ne propose pas de flux lisible directement pour cette vidéo. Vous pouvez la télécharger.")
                return false
            }
            let resume = history.entry(for: video.id)?.position ?? 0
            detail = nil
            queueOpen = false
            // Une vidéo qui démarre n'a plus rien à faire dans la file, d'où qu'elle ait été lancée.
            queue.remove(video.id)
            if playerMinimized, playing != nil { pendingMini = true }
            playing = PlayableMedia(stream: loaded, url: url, startPosition: resume, upNext: nextVideo(after: video))
            return true
        } catch {
            streamError = error.localizedDescription
            return false
        }
    }

    // MARK: File d'attente

    /// Lit la tête de la file. Une vidéo qui ne démarre pas est écartée et la suivante tente sa chance :
    /// la file ne reste jamais bloquée sur une vidéo illisible.
    func playQueueHead() async {
        while let video = queue.videos.first {
            queue.remove(video.id)
            if await watch(video) { return }
        }
    }

    /// Ajoute une vidéo à la file (en tête avec `next`), avec un message annulable.
    func enqueue(_ video: VideoSummary, next: Bool = false) {
        guard playing?.video.id != video.id else {
            show(toast: L("Cette vidéo est déjà en cours de lecture"))
            return
        }
        let before = queue.videos
        queue.add(video, next: next)
        let count = queue.videos.count
        show(toast: next ? L("Sera lue juste après") : L("Ajoutée à la file d'attente ({0})", count)) { [weak self] in
            self?.queue.restore(before)
        }
    }

    func dequeue(_ video: VideoSummary) {
        guard let index = queue.videos.firstIndex(where: { $0.id == video.id }) else { return }
        queue.remove(video.id)
        show(toast: L("Retirée de la file d'attente")) { [weak self] in self?.queue.insert(video, at: index) }
    }

    func toggleQueue(_ video: VideoSummary) {
        if queue.contains(video.id) { dequeue(video) } else { enqueue(video) }
    }

    /// Vidéo qui suit celle-ci dans la liste où l'utilisateur l'a trouvée : c'est elle que le lecteur
    /// propose d'enchaîner. La page ouverte passe d'abord, puis les listes de l'accueil.
    func nextVideo(after video: VideoSummary) -> VideoSummary? {
        var lists: [[VideoSummary]] = [watchLater.videos]
        if tab == .search { lists.append(results) }
        if tab == .categories, let category { lists += (categoryRows[category.id] ?? []).map(\.items) }
        if tab == .subscriptions { lists.insert(subscriptions.feed, at: 0) }
        lists.append(subscriptions.feed)
        lists += aiRows.map(\.items)
        lists += rows.map(\.items)
        lists.append(results)
        for list in lists {
            if let index = list.firstIndex(where: { $0.id == video.id }), index + 1 < list.count { return list[index + 1] }
        }
        return nil
    }

    // MARK: Films et séries du disque

    /// Cherche chez TMDB les affiches manquantes des films et séries du disque.
    func refreshArtwork(force: Bool = false) async {
        await artwork.fetchMissing(catalog: local.catalog, info: local.info, force: force)
    }

    /// Lit un film ou un épisode trouvé sur le disque. Un fichier que le lecteur système ne lit pas
    /// tel quel (MKV) est d'abord recopié dans un MP4 temporaire, sans réencodage : une à deux secondes.
    func playLocal(path: String) async {
        guard localPreparing == nil else { return }
        localPreparing = path
        localCancelled = false
        streamError = nil
        defer { localPreparing = nil; localProcess = nil }

        var title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        var detailLine = L("Fichier local")
        if let series = local.catalog.series.first(where: { $0.episodes.contains { $0.path == path } }),
           let episode = series.episodes.first(where: { $0.path == path }) {
            title = series.title
            detailLine = L("S{0} : É{1}", episode.season, episode.number) + (episode.title.map { " · \($0)" } ?? "")
        } else if let movie = local.catalog.movies.first(where: { $0.path == path }) {
            title = movie.title
            detailLine = movie.year.map(String.init) ?? L("Film")
        }
        do {
            let prepared = try await MediaPreparer.prepare(path) { process in
                DispatchQueue.main.async { self.localProcess = process }
            }
            guard !localCancelled else { return }
            let saved = local.position(for: path)
            let resume = saved.map { $0.finished ? 0 : $0.position } ?? 0
            detail = nil
            localSeries = nil
            localMovie = nil
            if playerMinimized, playing != nil { pendingMini = true }
            playing = PlayableMedia(localPath: path, title: title, detailLine: detailLine, prepared: prepared,
                                    startPosition: resume, nextPath: local.episode(after: path)?.episode.path)
        } catch {
            // Une annulation arrête ffmpeg, qui renvoie alors une erreur : ce n'en est pas une pour l'utilisateur.
            if !localCancelled { streamError = error.localizedDescription }
        }
    }

    func cancelLocalPreparation() {
        guard localPreparing != nil else { return }
        localCancelled = true
        localProcess?.terminate()
    }

    // MARK: Catégories

    private struct CategoryCache: Codable {
        var entries: [String: Entry] = [:]
        struct Entry: Codable {
            let date: Date
            let rows: [HomeRow]
            var art: ChannelArt? = nil
        }
    }

    private var categoryCacheFile: URL { Paths.support.appendingPathComponent("categories.json") }

    private func readCategoryCache() -> CategoryCache {
        guard let data = try? Data(contentsOf: categoryCacheFile),
              let cache = try? JSONDecoder().decode(CategoryCache.self, from: data) else { return CategoryCache() }
        return cache
    }

    func open(_ category: Category) {
        tab = .categories
        categoryErrors[category.id] = nil
        self.category = category
    }

    /// Ouvre la page d'une chaîne YouTube, depuis une vidéo : la fiche ouverte se referme.
    func openChannel(id: String, name: String) {
        detail = nil
        subscriptions.markSeen(channel: id)
        open(Category.followed(FollowedChannel(id: id, name: name)))
    }

    /// Charge les rangées d'une catégorie : cache disque de 6 h, sinon recherches en parallèle.
    func loadCategory(_ category: Category, force: Bool) async {
        guard !categoryLoading.contains(category.id) else { return }
        let cached = readCategoryCache().entries[category.id]
        if let cached, categoryRows[category.id] == nil { categoryRows[category.id] = cached.rows }
        if let art = cached?.art, channelArt[category.id] == nil { channelArt[category.id] = art }
        // Une page de chaîne mise en cache avant l'arrivée des visuels est rechargée une fois pour les obtenir.
        let missingArt = category.isChannel && channelArt[category.id] == nil && cached?.art == nil
        if !force, !missingArt, let cached, Date().timeIntervalSince(cached.date) < 6 * 3600, !cached.rows.isEmpty {
            await restoreCachedTitles(category.id, cached: cached)
            return
        }
        guard engine.path != nil else {
            if categoryRows[category.id] == nil { categoryErrors[category.id] = EngineError.missing.localizedDescription }
            return
        }
        categoryLoading.insert(category.id)
        categoryErrors[category.id] = nil
        let limit = category.rows.count == 1 ? 36 : 18
        var loaded: [Int: HomeRow] = [:]
        var firstError: String?
        let wantsArt = category.isChannel
        await withTaskGroup(of: (Int, HomeRow?, String?, ChannelArt?).self) { group in
            for (index, row) in category.rows.enumerated() {
                group.addTask {
                    do {
                        let listed = try await Engine.list(row.query, limit: limit)
                        return (index, HomeRow(title: row.title, query: row.query, items: listed.videos), nil,
                                wantsArt && index == 0 ? listed.art : nil)
                    } catch {
                        return (index, nil, error.localizedDescription, nil)
                    }
                }
            }
            for await (index, row, error, art) in group {
                if let art { channelArt[category.id] = art }
                if let row, !row.items.isEmpty {
                    loaded[index] = row
                    categoryRows[category.id] = loaded.keys.sorted().compactMap { loaded[$0] }
                }
                if let error, firstError == nil { firstError = error }
            }
        }
        categoryLoading.remove(category.id)
        // Chaîne sans visuel trouvé : on le note, pour ne pas la recharger à chaque ouverture.
        if wantsArt, !loaded.isEmpty, channelArt[category.id] == nil { channelArt[category.id] = ChannelArt() }
        guard !loaded.isEmpty else {
            if categoryRows[category.id] == nil { categoryErrors[category.id] = firstError ?? L("Aucune vidéo trouvée.") }
            return
        }
        // Sous le pilote de test, le cache des catégories de l'utilisateur n'est pas réécrit.
        guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
        var cache = readCategoryCache()
        cache.entries[category.id] = .init(date: Date(), rows: categoryRows[category.id] ?? [], art: channelArt[category.id])
        if let data = try? JSONEncoder().encode(cache) { try? data.write(to: categoryCacheFile, options: .atomic) }
    }

    /// Un cache écrit avant que les titres d'origine soient connus peut contenir des traductions de YouTube :
    /// on les corrige sans relancer la recherche.
    private func restoreCachedTitles(_ id: String, cached: CategoryCache.Entry) async {
        var rows = cached.rows
        for index in rows.indices { rows[index].items = await OriginalTitles.shared.restore(rows[index].items) }
        guard rows != cached.rows else { return }
        categoryRows[id] = rows
        guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
        var cache = readCategoryCache()
        cache.entries[id] = .init(date: cached.date, rows: rows, art: cached.art)
        if let data = try? JSONEncoder().encode(cache) { try? data.write(to: categoryCacheFile, options: .atomic) }
    }

    // MARK: Suggestions par Claude

    private struct SuggestionCache: Codable {
        let date: Date
        let fingerprint: String
        let rows: [HomeRow]
    }

    /// Ce qui est envoyé à l'API : titres et chaînes de la bibliothèque, avancement, recherches récentes.
    var tasteProfile: TasteProfile {
        struct Seen { let title: String; let channel: String?; let percent: Int?; let date: Date }
        var seen = library.items.map {
            Seen(title: $0.title, channel: $0.channel, percent: $0.progress.map { Int($0 * 100) }, date: $0.lastPlayedAt ?? $0.addedAt)
        }
        let owned = Set(library.items.map(\.videoID))
        seen += history.entries.filter { !owned.contains($0.video.id) }.map {
            Seen(title: $0.video.title, channel: $0.video.channel, percent: $0.progress.map { Int($0 * 100) }, date: $0.date)
        }
        return TasteProfile(
            watched: seen.sorted { $0.date > $1.date }.prefix(30).map {
                TasteProfile.Watched(title: $0.title, channel: $0.channel, percent: $0.percent)
            },
            searches: recentSearches
        )
    }

    private func readSuggestionCache() -> SuggestionCache? {
        guard let data = try? Data(contentsOf: aiCacheFile) else { return nil }
        return try? JSONDecoder().decode(SuggestionCache.self, from: data)
    }

    private func loadCachedSuggestions() {
        guard aiEnabled, let cache = readSuggestionCache() else { return }
        aiRows = cache.rows
    }

    /// Interroge Claude seulement si l'historique a changé (et au plus une fois par heure),
    /// sauf demande explicite : chaque appel est facturé sur la clé de l'utilisateur.
    func refreshSuggestions(force: Bool) async {
        guard aiEnabled, !aiBusy, APIKeyStore.hasKey, engine.path != nil else { return }
        let profile = tasteProfile
        guard !profile.isEmpty else {
            aiError = L("Téléchargez ou cherchez quelques vidéos d'abord : Claude n'a encore rien pour vous connaître.")
            return
        }
        if !force, let cache = readSuggestionCache(),
           cache.fingerprint == profile.fingerprint || Date().timeIntervalSince(cache.date) < 3600 {
            // Rien de neuf : on réaffiche les suggestions déjà obtenues, sans appel.
            if aiRows.isEmpty { aiRows = cache.rows }
            aiError = nil
            return
        }
        aiBusy = true
        aiError = nil
        defer { aiBusy = false }
        do {
            let suggestions = try await ClaudeClient.suggest(for: profile)
            var rows: [HomeRow] = []
            for suggestion in suggestions {
                guard let items = try? await Engine.search(suggestion.query, limit: 18), !items.isEmpty else { continue }
                rows.append(HomeRow(title: suggestion.title, query: suggestion.query, items: items, reason: suggestion.reason))
                aiRows = rows
            }
            guard !rows.isEmpty else {
                aiError = L("Les suggestions de Claude n'ont donné aucun résultat.")
                return
            }
            // Sous le pilote de test, le cache des suggestions de l'utilisateur n'est pas réécrit.
            guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
            let cache = SuggestionCache(date: Date(), fingerprint: profile.fingerprint, rows: rows)
            if let data = try? JSONEncoder().encode(cache) { try? data.write(to: aiCacheFile, options: .atomic) }
        } catch {
            aiError = error.localizedDescription
        }
    }

    func clearSuggestions() {
        aiRows = []
        aiError = nil
        try? FileManager.default.removeItem(at: aiCacheFile)
    }

    // MARK: Recherche

    var recentSearches: [String] {
        UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []
    }

    /// Recherche écrite en langage courant : Claude en tire des mots-clés et des filtres (durée, date),
    /// puis la recherche part comme d'habitude. Toujours à la demande : chaque appel est facturé.
    func runSmartSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard !text.hasPrefix("http"), aiEnabled, APIKeyStore.hasKey else {
            runSearch()
            if !text.hasPrefix("http") { smartNote = L("Activez les suggestions par Claude dans Réglages → Accueil pour les recherches en langage naturel.") }
            return
        }
        tab = .search
        searching = true
        searchError = nil
        searchedQuery = text
        smartSearch = nil
        smartNote = nil
        searchToken += 1
        let token = searchToken
        FocusNav.mainWindow?.makeFirstResponder(nil)
        Task {
            var understood: SmartQuery?
            do {
                understood = try await ClaudeClient.understandSearch(text)
            } catch {
                guard token == searchToken else { return }
                smartNote = L("Claude n'a pas pu interpréter la demande ({0}). Voici la recherche classique.", error.localizedDescription)
            }
            guard token == searchToken else { return }
            smartSearch = understood
            // Ce sont les mots-clés qui rejoignent les recherches récentes, pas la phrase.
            if let keywords = understood?.query, ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil {
                var recent = recentSearches.filter { $0.caseInsensitiveCompare(keywords) != .orderedSame }
                recent.insert(keywords, at: 0)
                UserDefaults.standard.set(Array(recent.prefix(8)), forKey: "recentSearches")
            }
            do {
                if let understood {
                    // La coupe sur la durée éclaircit la liste : on en demande davantage.
                    var found = try await Engine.list(understood.target, limit: 60).videos
                    if let extra = understood.extraTarget, let more = try? await Engine.list(extra, limit: 40).videos {
                        // Les deux listes s'entrelacent, pour garder les plus pertinentes de chacune en tête.
                        var seen = Set<String>(), mixed: [VideoSummary] = []
                        for index in 0..<max(found.count, more.count) {
                            for list in [found, more] where index < list.count && seen.insert(list[index].id).inserted { mixed.append(list[index]) }
                        }
                        found = mixed
                    }
                    guard token == searchToken else { return }
                    let kept = found.filter(understood.accepts)
                    if kept.isEmpty, !found.isEmpty {
                        results = Array(found.prefix(40))
                        smartNote = L("Aucune vidéo ne respecte exactement la durée demandée : voici les plus proches.")
                    } else {
                        results = Array(kept.prefix(40))
                    }
                } else {
                    let found = try await Engine.search(text, limit: 40)
                    guard token == searchToken else { return }
                    results = found
                }
            } catch {
                guard token == searchToken else { return }
                results = []
                searchError = error.localizedDescription
            }
            searching = false
        }
    }

    func runSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        tab = .search
        searching = true
        searchError = nil
        searchedQuery = text
        smartSearch = nil
        smartNote = nil
        searchToken += 1
        let token = searchToken
        // Lancée, la recherche rend le clavier : les flèches parcourent alors les résultats.
        FocusNav.mainWindow?.makeFirstResponder(nil)
        // Sous le pilote de test, les recherches récentes de l'utilisateur ne sont pas touchées.
        if !text.hasPrefix("http"), ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil {
            var recent = recentSearches.filter { $0.caseInsensitiveCompare(text) != .orderedSame }
            recent.insert(text, at: 0)
            UserDefaults.standard.set(Array(recent.prefix(8)), forKey: "recentSearches")
        }
        Task {
            do {
                let found = try await Engine.search(text, limit: 40)
                guard token == searchToken else { return }
                results = found
                // Une URL de vidéo unique ouvre directement sa fiche.
                if text.hasPrefix("http"), found.count == 1 { detail = found[0] }
            } catch {
                guard token == searchToken else { return }
                results = []
                searchError = error.localizedDescription
            }
            searching = false
        }
    }

    // MARK: Détail et lecture

    func loadDetail(_ video: VideoSummary) async throws -> VideoDetail {
        // Les liens de flux expirent : au-delà de trois heures, on redemande la fiche.
        if let cached = detailCache[video.id], Date().timeIntervalSince(cached.fetchedAt) < 3 * 3600 { return cached }
        // Une seule analyse par vidéo à la fois : la fiche, l'aperçu au survol et le lecteur se la partagent.
        if let running = detailTasks[video.id] { return try await running.value }
        let id = video.id
        let task = Task { [weak self] in
            try await Engine.detail(for: video) { process in
                DispatchQueue.main.async { self?.detailProcesses[id] = process }
            }
        }
        detailTasks[id] = task
        defer {
            detailTasks[id] = nil
            detailProcesses[id] = nil
        }
        let detail = try await task.value
        detailCache[id] = detail
        return detail
    }

    /// Fiche déjà analysée et encore valable, sans rien lancer.
    func cachedDetail(_ videoID: String) -> VideoDetail? {
        detailCache[videoID].flatMap { Date().timeIntervalSince($0.fetchedAt) < 3 * 3600 ? $0 : nil }
    }

    /// Abandonne l'analyse en cours d'une vidéo, sauf si sa fiche ou son lecteur l'attendent.
    func cancelDetail(_ videoID: String) {
        guard detail?.id != videoID, streamLoading != videoID else { return }
        detailProcesses[videoID]?.terminate()
    }

    // MARK: Visuels des chaînes

    /// Avatar, bannière et nombre d'abonnés des chaînes déjà rencontrées, gardés d'un lancement à
    /// l'autre : sans cela, chaque lancement redemanderait chaque chaîne au moteur.
    private struct ChannelArtCache: Codable {
        var entries: [String: Entry] = [:]
        struct Entry: Codable {
            let date: Date
            let art: ChannelArt
        }
    }

    private var channelArtFile: URL { Paths.support.appendingPathComponent("channels.json") }
    /// Au-delà, la chaîne est redemandée en arrière-plan : l'avatar gardé reste affiché en attendant.
    private static let channelArtLifetime: TimeInterval = 14 * 86400

    private func readChannelArtCache() -> ChannelArtCache {
        guard let data = try? Data(contentsOf: channelArtFile),
              let cache = try? JSONDecoder().decode(ChannelArtCache.self, from: data) else { return ChannelArtCache() }
        return cache
    }

    private func loadCachedChannelArt() {
        for (id, entry) in readChannelArtCache().entries {
            channelArt["abo-\(id)"] = entry.art
            channelArtDates[id] = entry.date
        }
    }

    /// Avatar et nombre d'abonnés d'une chaîne, pour le lecteur et le menu. Une requête légère au
    /// moteur la première fois, puis le cache disque.
    func loadChannelArt(id: String) async {
        let key = "abo-\(id)"
        let fresh = channelArtDates[id].map { Date().timeIntervalSince($0) < Self.channelArtLifetime } ?? false
        guard channelArt[key] == nil || (channelArtDates[id] != nil && !fresh) else { return }
        guard engine.path != nil, !artLoading.contains(id) else { return }
        artLoading.insert(id)
        defer { artLoading.remove(id) }
        guard let listed = try? await Engine.list("https://www.youtube.com/channel/\(id)/videos", limit: 1) else { return }
        guard let art = listed.art else {
            // Rien d'exploitable : on ne redemande pas pendant cette session, et on garde l'ancien visuel.
            if channelArt[key] == nil { channelArt[key] = ChannelArt() }
            channelArtDates[id] = Date()
            return
        }
        channelArt[key] = art
        channelArtDates[id] = Date()
        // Sous le pilote de test, le cache de l'utilisateur n'est pas réécrit.
        guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
        var cache = readChannelArtCache()
        cache.entries[id] = .init(date: Date(), art: art)
        if let data = try? JSONEncoder().encode(cache) { try? data.write(to: channelArtFile, options: .atomic) }
    }

    func cancelSearch() {
        searchToken += 1
        searching = false
        searchError = nil
    }

    func play(_ item: LibraryItem) {
        if item.playable {
            detail = nil
            if playerMinimized, playing != nil { pendingMini = true }
            playing = PlayableMedia(item: item)
        } else {
            NSWorkspace.shared.open(item.mediaURL)
        }
    }
}
