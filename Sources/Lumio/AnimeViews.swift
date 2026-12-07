import SwiftUI

// Onglet « Animés » : le catalogue d'AniList et les épisodes trouvés par un serveur Kuro.

// MARK: - Page de l'onglet

struct AnimeTabView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var anime: AnimeLibrary
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var subtitle: String {
        var parts = ["Catalogue AniList, épisodes trouvés par Kuro"]
        if !anime.providerName.isEmpty { parts.append(anime.providerName) }
        parts.append(anime.versionLabel)
        return parts.joined(separator: " · ")
    }

    var body: some View {
        PageScaffold(title: "Animés", subtitle: subtitle) {
            toolbar

            if !anime.searchedText.isEmpty || anime.searching {
                searchResults
            } else if anime.rows.isEmpty {
                if anime.loading {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Kuro charge le catalogue…").font(.system(size: 13)).foregroundStyle(Theme.dim)
                    }
                    .padding(.top, 30)
                } else if let error = anime.error {
                    unavailable(error)
                }
                resumeRow
            } else {
                resumeRow
                ForEach(anime.rows) { row in
                    AnimeShelf(title: row.title, items: row.items)
                }
            }
        }
        .onAppear { query = anime.searchedText }
        .task { await anime.load() }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
                TextField("Rechercher un animé", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searchFocused)
                    .onSubmit { Task { await anime.search(query) } }
                if !query.isEmpty {
                    Button {
                        query = ""
                        Task { await anime.search("") }
                    } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.faint) }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(width: 300, height: 32)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(searchFocused ? 0.7 : 0.22)))

            AnimeVersionPicker()

            if anime.providers.count > 1 {
                AnimeProviderMenu()
            }

            Spacer()

            Button { Task { await anime.load(force: true) } } label: {
                Label(anime.loading ? "Chargement…" : "Actualiser", systemImage: "arrow.clockwise")
            }
            .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.14), text: .white))
            .disabled(anime.loading)
        }
    }

    @ViewBuilder
    private var resumeRow: some View {
        let resume = anime.inProgress
        if !resume.isEmpty {
            AnimeShelf(title: "Reprendre", items: resume.map(\.anime), resume: true)
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(anime.searching ? "Recherche…" : "Résultats pour « \(anime.searchedText) »")
                    .font(.system(size: 19, weight: .bold))
                if anime.searching { ProgressView().controlSize(.small) }
            }
            if !anime.searching, anime.searchResults.isEmpty {
                if let error = anime.error {
                    unavailable(error)
                } else {
                    EmptyState(symbol: "magnifyingglass", title: "Aucun animé trouvé",
                               message: "AniList ne connaît aucune œuvre de ce nom. Essayez le titre japonais ou anglais.")
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 16)], alignment: .leading, spacing: 24) {
                    ForEach(anime.searchResults) { item in
                        AnimeCard(anime: item)
                    }
                }
            }
        }
    }

    private func unavailable(_ error: String) -> some View {
        VStack(spacing: 0) {
            EmptyState(symbol: "sparkles.tv",
                       title: anime.serverReachable ? "Kuro n'a pas pu charger le catalogue" : "Le serveur Kuro n'a pas répondu",
                       message: error,
                       actionTitle: "Réessayer") { Task { await anime.load(force: true) } }
            Text("Adresse : \(KuroSettings.serverURL?.absoluteString ?? "—") · à changer dans Réglages → Animés (Kuro)")
                .font(.system(size: 12)).foregroundStyle(Theme.faint)
            Button("Ouvrir les réglages") { state.tab = .settings }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Choix de la version et de l'extension

struct AnimeVersionPicker: View {
    @EnvironmentObject var anime: AnimeLibrary

    var body: some View {
        HStack(spacing: 6) {
            Chip(label: "VOSTFR", selected: !anime.dubbed) { anime.dubbed = false }
            Chip(label: "VF", selected: anime.dubbed) { anime.dubbed = true }
        }
        .help("Version sous-titrée ou doublée en français")
    }
}

struct AnimeProviderMenu: View {
    @EnvironmentObject var anime: AnimeLibrary

    var body: some View {
        Menu {
            ForEach(anime.providers) { provider in
                Button {
                    anime.provider = provider.id
                } label: {
                    if provider.id == anime.provider { Label(provider.name, systemImage: "checkmark") } else { Text(provider.name) }
                }
            }
        } label: {
            Label(anime.providerName.isEmpty ? "Extension" : anime.providerName, systemImage: "puzzlepiece.extension")
                .font(.system(size: 12.5, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Extension de Kuro qui cherche les épisodes")
    }
}

// MARK: - Rangée et carte

struct AnimeShelf: View {
    let title: String
    let items: [Anime]
    var resume = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 19, weight: .bold))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(items) { item in
                        AnimeCard(anime: item, resume: resume).frame(width: 168)
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 6)
            }
            .padding(.horizontal, -6)
        }
        .padding(.top, 4)
    }
}

/// Affiche d'une œuvre, son titre et ce qu'on en a vu.
struct AnimeCard: View {
    let anime: Anime
    var resume = false
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: AnimeLibrary
    @State private var hover = false

    private var progress: AnimeProgress? { library.progress[anime.id] }

    private var subtitle: String {
        if resume, let progress {
            if let fraction = progress.progress, fraction > 0 { return "Épisode \(progress.episode) en cours" }
            return "Épisode \(progress.nextEpisode) à voir"
        }
        return anime.subtitleLine
    }

    private func open() { state.animeDetail = library.completed(anime) }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 9) {
                Color.clear
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay(RemoteImage(urls: anime.posterURLs))
                    .overlay(Color.black.opacity(hover ? 0.3 : 0))
                    .overlay {
                        Image(systemName: resume ? "play.circle.fill" : "info.circle.fill")
                            .font(.system(size: 36)).foregroundStyle(.white)
                            .shadow(radius: 8).opacity(hover ? 1 : 0)
                    }
                    .overlay(alignment: .topTrailing) {
                        if let score = anime.meanScore, score > 0, !resume {
                            Text("\(score) %")
                                .font(.system(size: 11, weight: .heavy))
                                .padding(.horizontal, 6).padding(.vertical, 3)
                                .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 4))
                                .padding(7)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if resume, let fraction = progress?.progress {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Color.white.opacity(0.3)
                                    Theme.accent.frame(width: geo.size.width * fraction)
                                }
                            }
                            .frame(height: 3)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .shadow(color: .black.opacity(hover ? 0.7 : 0), radius: 16, y: 8)
                    .keyFocusable(activate: open, play: { Task { await state.playAnimeResume(library.completed(anime)) } })
                VStack(alignment: .leading, spacing: 3) {
                    Text(anime.name).font(.system(size: 13, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.system(size: 11.5)).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(hover ? 1.05 : 1)
        .zIndex(hover ? 1 : 0)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: hover)
        .onHover { hover = $0 }
        .contextMenu {
            Button("Lire") { Task { await state.playAnimeResume(library.completed(anime)) } }
            Button("Ouvrir la fiche") { open() }
            if progress != nil {
                Divider()
                Button("Retirer de « Reprendre »") { library.forget(anime.id) }
            }
        }
    }
}

// MARK: - Fiche d'une œuvre

/// Fiche en surimpression : bandeau, lecture, description d'AniList, puis la liste des épisodes
/// que l'extension choisie trouve. Se ferme par la croix, Échap ou un clic en dehors du panneau.
struct AnimeDetailOverlay: View {
    let anime: Anime
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: AnimeLibrary
    @State private var episodes: [AnimeEpisode] = []
    @State private var loadingEpisodes = false
    @State private var episodeError: String?
    @AppStorage(KuroSettings.serverChoiceKey) private var serverChoice = ""

    private var full: Anime { library.completed(anime) }
    private var progress: AnimeProgress? { library.progress[anime.id] }

    private func close() { state.animeDetail = nil }

    /// Rechargé à chaque changement d'extension ou de version.
    private var episodesKey: String { "\(anime.id)|\(library.provider)|\(library.dubbed)" }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.72).ignoresSafeArea().onTapGesture { close() }

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        VStack(alignment: .leading, spacing: 24) {
                            about
                            Divider().overlay(Color.white.opacity(0.12))
                            episodeList
                        }
                        .padding(.horizontal, 40)
                        .padding(.top, 10)
                        .padding(.bottom, 34)
                    }
                    .frame(width: 880)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.7), radius: 40, y: 20)
                    .onTapGesture {}
                    .padding(.vertical, 44)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                    .contentShape(Rectangle())
                    .onTapGesture { close() }
                }
            }
        }
        .onExitCommand { close() }
        .task(id: episodesKey) { await loadEpisodes(force: false) }
    }

    private func loadEpisodes(force: Bool) async {
        if let cached = library.cachedEpisodes(for: anime.id), !force {
            episodes = cached
            episodeError = nil
            return
        }
        loadingEpisodes = true
        episodeError = nil
        defer { loadingEpisodes = false }
        do {
            episodes = try await library.episodes(for: anime, force: force)
        } catch {
            guard !(error is CancellationError) else { return }
            episodes = []
            episodeError = error.localizedDescription
        }
    }

    // MARK: Bandeau

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urls: full.bannerURLs)
            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .leading, endPoint: .center)
            LinearGradient(colors: [.clear, Theme.surface.opacity(0.55), Theme.surface], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 14) {
                Text(full.name)
                    .font(.system(size: 34, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.7), radius: 8)
                if let english = full.title?.english, english != full.name {
                    Text(english).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                        .shadow(color: .black.opacity(0.7), radius: 6)
                }
                playButton
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 22)
        }
        .frame(height: 400)
        .clipped()
        .overlay(alignment: .topTrailing) {
            IconButton(symbol: "xmark", size: 14) { close() }.padding(16)
        }
    }

    private var playButton: some View {
        let next = progress?.nextEpisode ?? episodes.first?.number ?? 1
        let started = progress != nil
        // Tant que la liste se charge, on laisse tenter sa chance ; une fois chargée, elle fait foi.
        let available = (loadingEpisodes && episodes.isEmpty) || episodes.contains { $0.number == next }
        let preparing = state.animePreparing == "\(anime.id)-\(next)"
        return HStack(spacing: 12) {
            if !available, !started {
                Label("Aucun épisode disponible pour l'instant", systemImage: "play.slash")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
            } else {
            Button { Task { await state.playAnime(full, episode: next) } } label: {
                HStack(spacing: 8) {
                    if preparing { ProgressView().controlSize(.small).tint(.black) } else { Image(systemName: "play.fill") }
                    Text(started ? "Reprendre l'épisode \(next)" : "Lecture")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(state.animePreparing != nil || !available)
            .opacity(available ? 1 : 0.45)
            }
            if started, !available, !loadingEpisodes {
                Text("Épisode \(next) pas encore disponible").font(.system(size: 13)).foregroundStyle(.white.opacity(0.8))
            }
        }
    }

    // MARK: À propos

    private var about: some View {
        HStack(alignment: .top, spacing: 36) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    if let year = full.year { Text(String(year)).foregroundStyle(.green).fontWeight(.bold) }
                    ForEach(facts, id: \.self) { Text($0) }
                }
                .font(.system(size: 13.5))

                let text = full.plainDescription
                if text.isEmpty {
                    Text("AniList ne donne pas de description pour cette œuvre.")
                        .font(.system(size: 13)).foregroundStyle(Theme.dim)
                } else {
                    Text(text)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineSpacing(4)
                        .textSelection(.enabled)
                    Text("Description : AniList").font(.system(size: 11.5)).foregroundStyle(Theme.faint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 9) {
                if let genres = full.genres, !genres.isEmpty { sideLine("Genres", genres.joined(separator: ", ")) }
                if let native = full.title?.native { sideLine("Titre original", native) }
                if let status = full.statusLabel { sideLine("Statut", status) }
                if let next = full.nextAiringEpisode?.episode, let at = full.nextAiringEpisode?.airingAt {
                    sideLine("Prochain épisode", "\(next), \(Date(timeIntervalSince1970: TimeInterval(at)).formatted(date: .abbreviated, time: .shortened))")
                }
                if let minutes = full.duration, minutes > 0 { sideLine("Durée", "\(minutes) min par épisode") }
                if !full.posterURLs.isEmpty {
                    OptionalRemoteImage(url: full.posterURLs[0], size: CGSize(width: 130, height: 195)) {
                        Text("Images : AniList").font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                    }
                    .padding(.top, 6)
                }
            }
            .frame(width: 250, alignment: .leading)
        }
    }

    private var facts: [String] {
        var list: [String] = []
        if let label = full.formatLabel { list.append(label) }
        if let count = full.episodes, count > 0, full.format != "MOVIE" { list.append("\(count) épisodes") }
        if let score = full.meanScore, score > 0 { list.append("\(score) %") }
        return list
    }

    private func sideLine(_ label: String, _ value: String) -> some View {
        (Text("\(label) : ").foregroundStyle(Theme.faint) + Text(value).foregroundStyle(.white.opacity(0.85)))
            .font(.system(size: 12.5))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Épisodes

    private var episodeList: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text("Épisodes").font(.system(size: 21, weight: .bold))
                if !episodes.isEmpty {
                    Text("\(episodes.count)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.dim)
                }
                Spacer()
                AnimeVersionPicker()
                if library.providers.count > 1 { AnimeProviderMenu() }
                serverMenu
            }

            if loadingEpisodes {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("\(library.providerName.isEmpty ? "Kuro" : library.providerName) cherche les épisodes…")
                        .font(.system(size: 13)).foregroundStyle(Theme.dim)
                }
                .padding(.vertical, 20)
            } else if let episodeError {
                VStack(alignment: .leading, spacing: 10) {
                    Text(episodeError).font(.system(size: 13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    Button("Réessayer") { Task { await loadEpisodes(force: true) } }
                        .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.14), text: .white))
                }
                .padding(.vertical, 10)
            } else if episodes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("« \(library.providerName) » n'a trouvé aucun épisode de cette œuvre en \(library.versionLabel). Essayez l'autre version ou une autre extension ; si aucune œuvre ne donne rien, le site de l'extension a peut-être changé : mettez-la à jour dans Kuro.")
                        .font(.system(size: 13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    Button("Réessayer") { Task { await loadEpisodes(force: true) } }
                        .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.14), text: .white))
                }
                .padding(.vertical, 10)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(episodes) { episode in
                        AnimeEpisodeRow(anime: full, episode: episode,
                                        current: progress?.nextEpisode == episode.number)
                        Divider().overlay(Color.white.opacity(0.06))
                    }
                }
            }
        }
    }

    /// Serveur d'hébergement préféré, quand l'extension en connaît plusieurs ; « Automatique » prend le meilleur.
    @ViewBuilder
    private var serverMenu: some View {
        let servers = library.providers.first { $0.id == library.provider }?.episodeServers ?? []
        if !servers.isEmpty {
            Menu {
                Button { serverChoice = "" } label: {
                    if serverChoice.isEmpty { Label("Automatique", systemImage: "checkmark") } else { Text("Automatique") }
                }
                Divider()
                ForEach(servers, id: \.self) { server in
                    Button { serverChoice = server } label: {
                        if serverChoice == server { Label(server, systemImage: "checkmark") } else { Text(server) }
                    }
                }
            } label: {
                Label(serverChoice.isEmpty ? "Serveur auto" : serverChoice, systemImage: "server.rack")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Hébergeur essayé en premier")
        }
    }
}

struct AnimeEpisodeRow: View {
    let anime: Anime
    let episode: AnimeEpisode
    let current: Bool
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: AnimeLibrary
    @State private var hover = false

    var body: some View {
        let preparing = state.animePreparing == "\(anime.id)-\(episode.number)"
        let fraction = library.position(mediaID: anime.id, episode: episode.number)
        let finished = library.isFinished(mediaID: anime.id, episode: episode.number)
        Button { Task { await state.playAnime(anime, episode: episode.number) } } label: {
            HStack(spacing: 16) {
                Text("\(episode.number)")
                    .font(.system(size: 20, weight: .semibold).monospacedDigit())
                    .foregroundStyle(current ? Theme.accent : Theme.dim)
                    .frame(width: 40)
                Color.clear
                    .frame(width: 150, height: 84)
                    .overlay(RemoteImage(urls: [episode.image].compactMap { $0 }.compactMap(URL.init(string:)) + anime.bannerURLs))
                    .overlay {
                        if preparing { ProgressView().controlSize(.small) }
                        else if hover { Image(systemName: "play.circle.fill").font(.system(size: 30)).shadow(radius: 6) }
                    }
                    .overlay(alignment: .bottom) {
                        if let fraction {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Color.white.opacity(0.3)
                                    Theme.accent.frame(width: geo.size.width * fraction)
                                }
                            }
                            .frame(height: 3)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(episode.label).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        if episode.isFiller == true {
                            Text("Hors-série").font(.system(size: 10.5, weight: .bold))
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
                        }
                        if finished {
                            Label("Vu", systemImage: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.dim)
                        }
                    }
                    if let text = episode.description, !text.isEmpty {
                        Text(text).font(.system(size: 12.5)).foregroundStyle(Theme.dim).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
            .background(hover ? Color.white.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(state.animePreparing != nil)
        .onHover { hover = $0 }
    }
}
