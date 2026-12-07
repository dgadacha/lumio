import SwiftUI

// État de l'onglet « Animés » : rangées du catalogue, extensions de Kuro, choix VOSTFR / VF, et la
// progression de visionnage, gardée dans Lumio (rien n'est renvoyé à Kuro ni à AniList).

/// Où l'on en est d'une œuvre : l'épisode en cours, sa position, et les épisodes vus jusqu'au bout.
struct AnimeProgress: Codable, Hashable {
    var anime: Anime
    var episode: Int
    var position: Double
    var duration: Double
    var date: Date
    var finished: Set<Int> = []
    var positions: [Int: Double] = [:]
    var durations: [Int: Double] = [:]

    /// Épisode à lancer : celui en cours, ou le suivant s'il a été vu jusqu'au bout.
    var nextEpisode: Int { finished.contains(episode) ? episode + 1 : episode }

    var progress: Double? {
        guard duration > 0, !finished.contains(episode) else { return nil }
        return min(max(position / duration, 0), 1)
    }
}

struct AnimeRow: Identifiable, Hashable {
    let id: String
    let title: String
    var items: [Anime]
}

@MainActor
final class AnimeLibrary: ObservableObject {
    @Published var rows: [AnimeRow] = []
    @Published var loading = false
    @Published var error: String?
    /// Faux quand Kuro lui-même n'a pas répondu (et pas seulement AniList derrière lui).
    @Published var serverReachable = true
    @Published var lastLoad: Date?

    @Published var searchText = ""
    @Published var searchResults: [Anime] = []
    @Published var searching = false
    @Published var searchedText = ""

    @Published var providers: [AnimeProvider] = []
    @Published var provider: String = UserDefaults.standard.string(forKey: KuroSettings.providerKey) ?? "" {
        didSet { UserDefaults.standard.set(provider, forKey: KuroSettings.providerKey) }
    }
    /// Version française plutôt que sous-titrée.
    @Published var dubbed: Bool = UserDefaults.standard.bool(forKey: KuroSettings.dubbedKey) {
        didSet { UserDefaults.standard.set(dubbed, forKey: KuroSettings.dubbedKey) }
    }

    @Published private(set) var progress: [Int: AnimeProgress] = [:]
    /// Épisodes déjà listés, par œuvre, extension et version : la fiche et l'enchaînement s'en servent.
    @Published private(set) var episodeCache: [String: [AnimeEpisode]] = [:]
    /// Œuvres complétées par Kuro (titre, images, description) quand la carte n'en avait qu'une partie.
    @Published private(set) var media: [Int: Anime] = [:]

    private let progressFile = Paths.support.appendingPathComponent("anime-progress.json")
    private var searchToken = 0

    init() {
        if let data = try? Data(contentsOf: progressFile),
           let decoded = try? JSONDecoder().decode([AnimeProgress].self, from: data) {
            progress = Dictionary(decoded.map { ($0.anime.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }

    // MARK: Catalogue

    var providerName: String {
        providers.first { $0.id == provider }?.name ?? ""
    }

    var versionLabel: String { dubbed ? "VF" : "VOSTFR" }

    /// Rangées de l'accueil de l'onglet, chacune demandée à Kuro (qui interroge AniList).
    func load(force: Bool = false) async {
        guard !loading else { return }
        if !force, let lastLoad, Date().timeIntervalSince(lastLoad) < 1800, !rows.isEmpty { return }
        loading = true
        error = nil
        defer { loading = false }

        await loadProviders()

        let (season, year) = Self.currentSeason()
        let specs: [(String, String, () async throws -> [Anime])] = [
            ("trending", "Tendances", { try await KuroClient.list(sort: ["TRENDING_DESC", "POPULARITY_DESC"]) }),
            ("season", "Cette saison", { try await KuroClient.list(sort: ["POPULARITY_DESC"], season: season, year: year) }),
            ("top", "Les mieux notés", { try await KuroClient.list(sort: ["SCORE_DESC"]) }),
            ("popular", "Les plus populaires", { try await KuroClient.list(sort: ["POPULARITY_DESC"]) }),
        ]
        var loaded: [AnimeRow] = []
        var firstError: Error?
        for (id, title, fetch) in specs {
            do {
                let items = try await fetch()
                if !items.isEmpty { loaded.append(AnimeRow(id: id, title: title, items: items)) }
            } catch {
                if error is CancellationError { return }
                firstError = firstError ?? error
                // Un serveur injoignable le restera pour les rangées suivantes : inutile d'insister.
                if case KuroError.unreachable = error { break }
                if case KuroError.unauthorized = error { break }
            }
        }
        rows = loaded
        serverReachable = !(firstError.map { error in
            if case KuroError.unreachable = error { return true }
            if case KuroError.noServer = error { return true }
            return false
        } ?? false)
        if loaded.isEmpty, let firstError { self.error = firstError.localizedDescription }
        if !loaded.isEmpty { lastLoad = Date() }
    }

    func loadProviders() async {
        guard let list = try? await KuroClient.providers() else { return }
        providers = list
        if !list.contains(where: { $0.id == provider }), let first = list.first { provider = first.id }
    }

    func search(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        searchToken += 1
        let token = searchToken
        guard !text.isEmpty else {
            searchResults = []
            searchedText = ""
            return
        }
        searching = true
        defer { if token == searchToken { searching = false } }
        do {
            let results = try await KuroClient.list(sort: ["SEARCH_MATCH", "POPULARITY_DESC"], search: text, perPage: 30)
            guard token == searchToken else { return }
            searchResults = results
            searchedText = text
            error = nil
        } catch {
            guard token == searchToken, !(error is CancellationError) else { return }
            searchResults = []
            searchedText = text
            self.error = error.localizedDescription
        }
    }

    static func currentSeason(_ date: Date = Date()) -> (String, Int) {
        let parts = Calendar.current.dateComponents([.month, .year], from: date)
        let month = parts.month ?? 1
        // Les saisons de diffusion japonaises suivent les trimestres : hiver en janvier, automne en octobre.
        let season = month <= 3 ? "WINTER" : month <= 6 ? "SPRING" : month <= 9 ? "SUMMER" : "FALL"
        return (season, parts.year ?? 2026)
    }

    // MARK: Épisodes

    private func cacheKey(_ mediaID: Int) -> String { "\(mediaID)|\(provider)|\(dubbed)" }

    func cachedEpisodes(for mediaID: Int) -> [AnimeEpisode]? { episodeCache[cacheKey(mediaID)] }

    func completed(_ anime: Anime) -> Anime { media[anime.id] ?? anime }

    /// Garde la fiche d'une œuvre lancée, pour que la progression ait son titre et ses images.
    func remember(_ anime: Anime) {
        if media[anime.id] == nil, anime.title != nil { media[anime.id] = anime }
    }

    /// L'œuvre la plus complète connue pour cet identifiant.
    func known(_ id: Int) -> Anime {
        media[id] ?? progress[id]?.anime ?? Anime(id: id)
    }

    func episodes(for anime: Anime, force: Bool = false) async throws -> [AnimeEpisode] {
        if provider.isEmpty { await loadProviders() }
        guard !provider.isEmpty else {
            throw KuroError.server("aucune extension de streaming n'est installée dans Kuro")
        }
        let key = cacheKey(anime.id)
        if !force, let cached = episodeCache[key] { return cached }
        let result = try await KuroClient.episodes(mediaID: anime.id, provider: provider, dubbed: dubbed)
        episodeCache[key] = result.episodes
        if let full = result.media { media[anime.id] = full }
        return result.episodes
    }

    // MARK: Progression

    var inProgress: [AnimeProgress] {
        progress.values
            .filter { $0.progress != nil || ($0.anime.releasedEpisodes ?? Int.max) >= $0.nextEpisode }
            .sorted { $0.date > $1.date }
    }

    func position(mediaID: Int, episode: Int) -> Double? {
        guard let entry = progress[mediaID], !entry.finished.contains(episode),
              let position = entry.positions[episode], let duration = entry.durations[episode], duration > 0 else { return nil }
        return min(max(position / duration, 0), 1)
    }

    func isFinished(mediaID: Int, episode: Int) -> Bool {
        progress[mediaID]?.finished.contains(episode) ?? false
    }

    func resumePosition(mediaID: Int, episode: Int) -> Double {
        guard let entry = progress[mediaID], !entry.finished.contains(episode) else { return 0 }
        return entry.positions[episode] ?? 0
    }

    func record(_ anime: Anime, episode: Int, position: Double, duration: Double) {
        var entry = progress[anime.id] ?? AnimeProgress(anime: anime, episode: episode, position: 0, duration: 0, date: Date())
        entry.anime = completed(anime)
        entry.episode = episode
        entry.date = Date()
        // Le générique de fin compte comme vu : au-delà de 92 %, l'épisode est terminé.
        let finished = duration > 0 && position > duration * 0.92
        if finished {
            entry.finished.insert(episode)
            entry.positions[episode] = nil
        } else {
            entry.positions[episode] = position
        }
        entry.durations[episode] = duration
        entry.position = finished ? 0 : position
        entry.duration = duration
        progress[anime.id] = entry
        save()
    }

    func forget(_ mediaID: Int) {
        progress[mediaID] = nil
        save()
    }

    private func save() {
        // Sous le pilote de test, rien n'est écrit dans la progression réelle de l'utilisateur.
        guard ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil else { return }
        if let data = try? JSONEncoder().encode(Array(progress.values)) { try? data.write(to: progressFile, options: .atomic) }
    }
}

// MARK: - Lecture

extension PlayableMedia {
    /// Épisode d'un animé, lu en streaming depuis l'hébergeur que l'extension de Kuro a trouvé.
    init(anime: Anime, episode: AnimeEpisode, source video: AnimeVideoSource, url: URL, version: String,
         startPosition: Double, nextEpisode: Int?) {
        id = "anime-\(anime.id)-\(episode.number)-\(video.server ?? "")"
        self.video = VideoSummary(id: "anime-\(anime.id)-\(episode.number)", title: anime.name, channel: nil,
                                  duration: nil, viewCount: nil, thumbnail: anime.bannerURLs.first?.absoluteString)
        detailLine = [episode.label, version, video.server].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        self.url = url
        kind = .video
        images = anime.bannerURLs
        var seen = Set<String>()
        subtitles = (video.subtitles ?? []).compactMap { track in
            guard let remote = URL(string: track.url), seen.insert(track.url).inserted else { return nil }
            let code = track.language ?? "?"
            return PlayerSubtitle(code: code, label: Fmt.language(code), url: remote)
        }
        self.startPosition = startPosition
        about = [episode.description, anime.plainDescription].compactMap { $0 }.first { !$0.isEmpty }
        uploadDate = anime.year.map { "\($0)0101" }
        source = .anime(mediaID: anime.id, episode: episode.number, nextEpisode: nextEpisode, server: video.server ?? "")
    }

    var isAnime: Bool {
        if case .anime = source { return true }
        return false
    }

    var nextAnimeEpisode: Int? {
        if case .anime(_, _, let next, _) = source { return next }
        return nil
    }

    /// Un épisode ou une vidéo est proposé à la suite.
    var hasNext: Bool { nextLocalPath != nil || upNext != nil || nextAnimeEpisode != nil }
}

extension AppState {
    /// Lit un épisode : Kuro demande à son extension les sources de l'épisode, puis Lumio ouvre la
    /// meilleure dans son lecteur. `excluding` écarte les serveurs qui ont déjà échoué.
    func playAnime(_ anime: Anime, episode number: Int, excluding: Set<String> = []) async {
        guard animePreparing == nil else { return }
        let key = "\(anime.id)-\(number)"
        // Un lancement normal redonne sa chance à chaque serveur ; seul « Essayer un autre serveur » en écarte.
        if excluding.isEmpty { animeFailedServers["anime-\(key)"] = nil }
        animePreparing = key
        streamError = nil
        defer { animePreparing = nil }
        self.anime.remember(anime)
        do {
            let episodes = try await self.anime.episodes(for: anime)
            guard let episode = episodes.first(where: { $0.number == number }) ?? (episodes.isEmpty ? nil : AnimeEpisode(number: number)) else {
                streamError = "L'extension « \(self.anime.providerName) » ne propose aucun épisode de \(anime.name) en \(self.anime.versionLabel)."
                return
            }
            let result = try await KuroClient.source(mediaID: anime.id, episode: number,
                                                     provider: self.anime.provider, dubbed: self.anime.dubbed)
            let preferred = UserDefaults.standard.string(forKey: KuroSettings.serverChoiceKey) ?? ""
            let candidates = Self.rank(result.videoSources ?? [], preferredServer: preferred)
                .filter { !excluding.contains($0.server ?? "") }
            guard let chosen = candidates.first, let url = KuroClient.playableURL(for: chosen) else {
                streamError = excluding.isEmpty
                    ? "Aucun serveur ne propose cet épisode en \(self.anime.versionLabel) pour le moment. Essayez l'autre version ou une autre extension."
                    : "Aucun autre serveur ne propose cet épisode."
                return
            }
            let full = self.anime.completed(anime)
            let next = episodes.first { $0.number > number }?.number
            animeDetail = nil
            detail = nil
            if playerMinimized, playing != nil { pendingMini = true }
            playing = PlayableMedia(anime: full, episode: episode, source: chosen, url: url,
                                    version: self.anime.versionLabel,
                                    startPosition: self.anime.resumePosition(mediaID: anime.id, episode: number),
                                    nextEpisode: next)
        } catch {
            if !(error is CancellationError) { streamError = error.localizedDescription }
        }
    }

    /// Le serveur choisi par l'utilisateur d'abord, puis les formats que le lecteur de macOS sait lire
    /// (MP4, HLS), puis la meilleure définition.
    static func rank(_ sources: [AnimeVideoSource], preferredServer: String) -> [AnimeVideoSource] {
        func score(_ source: AnimeVideoSource) -> Int {
            var value = source.height
            let type = (source.type ?? "").lowercased()
            if type == "mp4" || type == "m3u8" { value += 10_000 }
            if !preferredServer.isEmpty, source.server?.lowercased() == preferredServer.lowercased() { value += 100_000 }
            return value
        }
        return sources.filter { !$0.url.isEmpty }.sorted { score($0) > score($1) }
    }

    /// Reprend l'épisode en cours, ou lance le premier.
    func playAnimeResume(_ anime: Anime) async {
        let episode = self.anime.progress[anime.id]?.nextEpisode
            ?? self.anime.cachedEpisodes(for: anime.id)?.first?.number ?? 1
        await playAnime(anime, episode: episode)
    }

    func playAnimeNext(after media: PlayableMedia) async {
        guard case .anime(let id, _, let next?, _) = media.source else { return }
        await playAnime(self.anime.known(id), episode: next)
    }

    /// Le serveur en cours a échoué : on relance le même épisode sur le serveur suivant, à la même position.
    func retryAnimeOnAnotherServer(_ media: PlayableMedia, position: Double, duration: Double) async {
        guard case .anime(let id, let episode, _, let server) = media.source else { return }
        let anime = self.anime.known(id)
        if position > 1 { self.anime.record(anime, episode: episode, position: position, duration: duration) }
        var tried = animeFailedServers[media.video.id] ?? []
        tried.insert(server)
        animeFailedServers[media.video.id] = tried
        playing = nil
        await playAnime(anime, episode: episode, excluding: tried)
    }
}
