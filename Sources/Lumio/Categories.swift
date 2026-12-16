import SwiftUI

// MARK: - Catalogue

struct Category: Identifiable, Hashable {
    struct Row: Hashable {
        let title: String
        /// Mots-clés de recherche, ou lien d'une chaîne ou d'une playlist.
        let query: String
    }

    let id: String
    let name: String
    let tagline: String
    let symbol: String
    let hue: Double
    let isChannel: Bool
    let rows: [Row]
    /// Identifiant YouTube de la chaîne, quand la page est celle d'une chaîne ouverte depuis une vidéo
    /// ou depuis les abonnements : il permet de s'y abonner depuis son en-tête.
    var channelID: String? = nil

    var gradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hue: hue, saturation: 0.72, brightness: 0.62),
                Color(hue: (hue + 0.07).truncatingRemainder(dividingBy: 1), saturation: 0.85, brightness: 0.24),
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }

    private static func theme(_ id: String, _ name: String, _ tagline: String, _ symbol: String, _ hue: Double,
                              _ rows: [(String, String)]) -> Category {
        Category(id: id, name: name, tagline: tagline, symbol: symbol, hue: hue, isChannel: false,
                 rows: rows.map { Row(title: $0.0, query: $0.1) })
    }

    private static func channel(_ handle: String, _ name: String, _ tagline: String, _ symbol: String, _ hue: Double,
                                extra: [(String, String)] = []) -> Category {
        let base = "https://www.youtube.com/@\(handle)"
        return Category(
            id: "chaine-\(handle.lowercased())", name: name, tagline: tagline, symbol: symbol, hue: hue, isChannel: true,
            rows: [Row(title: L("Dernières vidéos"), query: "\(base)/videos")] + extra.map { Row(title: $0.0, query: $0.1) }
        )
    }

    /// Requête d'une rangée par défaut : YouTube est interrogé dans la langue de l'interface.
    private static func q(_ french: String, _ english: String) -> String { Lang.isFrench ? french : english }

    static let themes: [Category] = [
        theme("documentaires", L("Documentaires"), L("Le monde tel qu'il est, en long format."), "globe.europe.africa.fill", 0.38, [
            (L("Nature et vie sauvage"), q("documentaire animalier complet", "full wildlife documentary")),
            (L("Enquêtes et société"), q("documentaire société enquête complet", "full investigative documentary")),
            (L("Grands récits d'histoire"), q("documentaire histoire complet", "full history documentary")),
            (L("Sciences"), q("documentaire science complet", "full science documentary")),
        ]),
        theme("science", L("Science et espace"), L("Comprendre l'univers, de l'atome aux galaxies."), "sparkles", 0.62, [
            (L("Exploration spatiale"), q("documentaire espace univers", "space universe documentary")),
            (L("Vulgarisation"), q("vulgarisation scientifique", "science explained")),
            (L("Physique et mathématiques"), q("physique mathématiques expliquées", "physics mathematics explained")),
            (L("Le vivant"), q("biologie évolution documentaire", "biology evolution documentary")),
        ]),
        theme("histoire", L("Histoire"), L("Les époques, les empires et ceux qui les ont faits."), "building.columns.fill", 0.09, [
            (L("Antiquité"), q("documentaire antiquité rome égypte", "ancient rome egypt documentary")),
            (L("Moyen Âge"), q("documentaire moyen âge", "middle ages documentary")),
            (L("XXe siècle"), q("documentaire histoire xxe siècle", "20th century history documentary")),
            (L("Civilisations disparues"), q("documentaire civilisations disparues archéologie", "lost civilizations archaeology documentary")),
        ]),
        theme("cinema", L("Cinéma et séries"), L("Avant, pendant et après la séance."), "film.fill", 0.98, [
            (L("Bandes-annonces"), q("bande annonce officielle vf", "official trailer")),
            (L("Analyses de films"), q("analyse de film", "film analysis video essay")),
            (L("Courts métrages"), q("court métrage primé", "award winning short film")),
            (L("Dans les coulisses"), q("making of film tournage", "making of film behind the scenes")),
        ]),
        theme("musique", L("Musique live"), L("Concerts, sessions et scènes du monde entier."), "music.mic", 0.80, [
            (L("Concerts complets"), q("concert live complet", "full live concert")),
            (L("Sessions acoustiques"), q("live session acoustique", "acoustic live session")),
            (L("Classique"), q("concert orchestre symphonique", "symphony orchestra concert")),
            (L("Jazz"), q("jazz live concert", "jazz live concert")),
        ]),
        theme("voyage", L("Voyage et évasion"), L("Partir loin sans quitter le canapé."), "airplane", 0.53, [
            (L("Vues du ciel"), q("voyage 4k drone", "travel 4k drone")),
            (L("Carnets de route"), q("carnet de voyage documentaire", "travel documentary")),
            (L("Randonnée et grands espaces"), q("randonnée trek film", "hiking trek film")),
            (L("Voyages en train"), q("voyage en train documentaire", "train journey documentary")),
        ]),
        theme("cuisine", L("Cuisine"), L("Des gestes de chef aux cuisines de rue."), "fork.knife", 0.06, [
            (L("Recettes de chefs"), q("recette de chef", "chef recipe")),
            (L("Cuisines du monde"), q("cuisine du monde documentaire", "world cuisine documentary")),
            (L("Pâtisserie"), q("pâtisserie technique chef", "pastry chef technique")),
            (L("Cuisine de rue"), q("street food documentaire", "street food documentary")),
        ]),
        theme("tech", L("Tech et numérique"), L("Les machines, le code et ce qu'ils changent."), "cpu.fill", 0.58, [
            (L("Tests et nouveautés"), q("test high-tech", "tech review")),
            (L("L'informatique expliquée"), q("informatique expliquée", "computer science explained")),
            (L("Intelligence artificielle"), q("intelligence artificielle explication", "artificial intelligence explained")),
            (L("Rétro-informatique"), q("rétro informatique histoire ordinateur", "retro computing computer history")),
        ]),
        theme("sport", L("Sport et aventure"), L("L'effort, le risque et les grands exploits."), "figure.climbing", 0.30, [
            (L("Documentaires sportifs"), q("documentaire sport complet", "full sports documentary")),
            (L("Montagne et alpinisme"), q("film alpinisme escalade", "mountaineering climbing film")),
            (L("Mer et voile"), q("documentaire voile course au large", "offshore sailing race documentary")),
            (L("Exploits et records"), q("exploit sportif documentaire", "greatest sporting feats documentary")),
        ]),
        theme("jeux", L("Jeux vidéo"), L("L'histoire, la technique et la passion du jeu."), "gamecontroller.fill", 0.74, [
            (L("Histoire du jeu vidéo"), q("histoire du jeu vidéo documentaire", "video game history documentary")),
            (L("Création de jeux"), q("making of jeu vidéo développement", "making of video game development")),
            (L("Speedrun"), q("speedrun commenté", "speedrun commentary")),
            (L("Rétrogaming"), q("rétrogaming documentaire", "retro gaming documentary")),
        ]),
        theme("arts", L("Arts et culture"), L("Peinture, architecture, littérature et idées."), "paintpalette.fill", 0.90, [
            (L("Histoire de l'art"), q("histoire de l'art documentaire", "art history documentary")),
            (L("Architecture"), q("architecture documentaire", "architecture documentary")),
            (L("Littérature et idées"), q("conférence littérature philosophie", "literature philosophy lecture")),
            (L("Portraits d'artistes"), q("portrait artiste documentaire", "artist portrait documentary")),
        ]),
        theme("humour", L("Humour"), L("Spectacles, sketchs et seuls-en-scène."), "theatermasks.fill", 0.13, [
            (L("Spectacles complets"), q("spectacle humoriste complet", "full stand-up comedy special")),
            (L("Sketchs"), q("sketch humour", "comedy sketch")),
            (L("Stand-up"), q("stand up français", "stand up comedy")),
        ]),
    ]

    /// Chaînes proposées d'office : francophones en français, anglophones sinon.
    static let channels: [Category] = Lang.isFrench ? frenchChannels : englishChannels

    private static let englishChannels: [Category] = [
        channel("DWDocumentary", "DW Documentary", "Documentaries from around the world.", "tv.fill", 0.05, extra: [
            ("History", "dw documentary history"),
            ("Science and technology", "dw documentary science technology"),
            ("Society", "dw documentary society"),
        ]),
        channel("TED", "TED", "Talks on ideas, science and culture.", "books.vertical.fill", 0.76),
        channel("Vox", "Vox", "Explainers and video investigations.", "newspaper.fill", 0.60),
        channel("NatGeo", "National Geographic", "The world in pictures.", "globe", 0.56),
        channel("NASA", "NASA", "Space exploration, told by those who do it.", "atom", 0.50),
        channel("veritasium", "Veritasium", "Surprising science, explained.", "lightbulb.fill", 0.15),
        channel("crashcourse", "CrashCourse", "History, science and more, one lesson at a time.", "scroll.fill", 0.08),
        channel("bbcearth", "BBC Earth", "The living world, up close.", "leaf.fill", 0.36),
        channel("BlenderStudio", "Blender Studio", "Open animated films and how they are made.", "cube.transparent.fill", 0.07),
    ]

    private static let frenchChannels: [Category] = [
        channel("arte", "ARTE", "La chaîne culturelle européenne.", "tv.fill", 0.05, extra: [
            ("Documentaires", "arte documentaire complet"),
            ("Concerts", "arte concert live"),
            ("Reportages", "arte reportage"),
        ]),
        channel("franceculture", "France Culture", "Savoirs, idées et création.", "books.vertical.fill", 0.76),
        channel("lemondefr", "Le Monde", "Enquêtes vidéo et décryptages.", "newspaper.fill", 0.60),
        channel("TV5MONDE", "TV5MONDE", "La francophonie en images.", "globe", 0.56),
        channel("CNRS", "CNRS", "La recherche racontée par ceux qui la font.", "atom", 0.50),
        channel("ScienceEtonnante", "ScienceEtonnante", "La science qui surprend, expliquée.", "lightbulb.fill", 0.15),
        channel("notabenemovies", "Nota Bene", "L'histoire, avec passion.", "scroll.fill", 0.08),
        channel("DirtyBiology", "DirtyBiology", "Le vivant sous un angle inattendu.", "leaf.fill", 0.36),
        channel("BlenderStudio", "Blender Studio", "Films d'animation libres et leurs coulisses.", "cube.transparent.fill", 0.07),
    ]

    static let all = themes + channels

    /// Page d'une chaîne YouTube quelconque, suivie ou non ; la teinte découle de son identifiant, donc reste stable.
    static func followed(_ channel: FollowedChannel) -> Category {
        let hue = Double(channel.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
        return Category(id: "abo-\(channel.id)", name: channel.name, tagline: L("Chaîne YouTube"), symbol: "person.crop.rectangle.stack.fill",
                        hue: hue, isChannel: true, rows: [Row(title: L("Dernières vidéos"), query: channel.videosURL)],
                        channelID: channel.id)
    }
}

// MARK: - Onglet Catégories

struct CategoriesView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        PageScaffold(title: L("Catégories"), subtitle: L("Explorez par thème ou par chaîne.")) {
            section(L("Thèmes"), Category.themes)
            section(L("Chaînes"), Category.channels)
        }
    }

    private func section(_ title: String, _ categories: [Category]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.system(size: 19, weight: .bold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 14)], spacing: 14) {
                ForEach(categories) { category in
                    CategoryTile(category: category) { state.open(category) }
                }
            }
        }
        .padding(.bottom, 10)
    }
}

struct CategoryTile: View {
    let category: Category
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                category.gradient
                Image(systemName: category.symbol)
                    .font(.system(size: 76, weight: .bold))
                    .foregroundStyle(.white.opacity(0.2))
                    .rotationEffect(.degrees(-12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .offset(x: 14, y: 16)
                VStack(alignment: .leading, spacing: 3) {
                    if category.isChannel {
                        Text(L("CHAÎNE")).font(.system(size: 9.5, weight: .heavy)).kerning(1.6).opacity(0.75)
                    }
                    Text(category.name)
                        .font(.system(size: 18, weight: .heavy))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.4), radius: 4, y: 1)
                }
                .foregroundStyle(.white)
                .padding(14)
            }
            .frame(height: 118)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .keyFocusable(radius: 8, activate: action)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(hover ? 0.6 : 0), lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .scaleEffect(hover ? 1.04 : 1)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: hover)
        .onHover { hover = $0 && !FocusNav.shared.pointerParked }
    }
}

// MARK: - Page d'une catégorie

struct CategoryView: View {
    let category: Category
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var subscriptions: Subscriptions

    /// Chaînes proches, une fois demandées par le bouton de l'en-tête.
    @ViewBuilder private func similar(_ channelID: String) -> some View {
        let hits = state.similarChannels[channelID] ?? []
        if !hits.isEmpty || state.similarLoading.contains(channelID) || state.similarErrors[channelID] != nil {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Chaînes similaires")).font(.system(size: 19, weight: .bold))
                if !hits.isEmpty {
                    ChannelIdeasRow(hits: hits)
                } else if state.similarLoading.contains(channelID) {
                    Text(L("Claude cherche des chaînes proches, puis Lumio les vérifie sur YouTube…"))
                        .font(.system(size: 13)).foregroundStyle(Theme.dim)
                } else if let error = state.similarErrors[channelID] {
                    Text(error).font(.system(size: 13)).foregroundStyle(Theme.dim)
                }
            }
            .padding(.horizontal, 48)
        }
    }

    var body: some View {
        let factory = CardFactory(state: state, library: library)
        let rows = state.categoryRows[category.id] ?? []
        let loading = state.categoryLoading.contains(category.id)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                header

                if let channelID = category.channelID { similar(channelID) }

                // Une chaîne sans rangée thématique s'affiche en grille, comme un catalogue.
                if rows.count == 1, category.rows.count == 1, let only = rows.first {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(only.title).font(.system(size: 19, weight: .bold))
                        CardGrid(cards: only.items.map(factory.card))
                    }
                    .padding(.horizontal, 48)
                } else {
                    ForEach(rows) { row in
                        Shelf(title: row.title, cards: row.items.map(factory.card))
                    }
                }

                if loading, rows.isEmpty {
                    if category.rows.count == 1 {
                        SkeletonGrid().padding(.horizontal, 48)
                    } else {
                        ForEach(0..<3, id: \.self) { _ in SkeletonShelf() }
                    }
                } else if rows.isEmpty, let error = state.categoryErrors[category.id] {
                    // Seulement après un échec réel : avant le premier chargement, la page reste vide.
                    EmptyState(symbol: "wifi.slash", title: L("Catégorie indisponible"),
                               message: error,
                               actionTitle: L("Réessayer")) { Task { await state.loadCategory(category, force: true) } }
                }
            }
            .padding(.bottom, 60)
            .scrollMemory("cat-\(category.id)")
        }
        .task { await state.loadCategory(category, force: false) }
    }

    private var header: some View {
        let art = state.channelArt[category.id]
        return ZStack(alignment: .bottomLeading) {
            category.gradient
            if let banner = art?.banner.flatMap(URL.init(string:)) {
                // Bannière de la chaîne ; le dégradé reste dessous tant qu'elle n'est pas chargée.
                RemoteImage(urls: [banner], placeholder: .clear)
                Color.black.opacity(0.25)
            } else {
                Image(systemName: category.symbol)
                    .font(.system(size: 250, weight: .bold))
                    .foregroundStyle(.white.opacity(0.13))
                    .rotationEffect(.degrees(-12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .offset(x: -40, y: 30)
            }
            LinearGradient(colors: [.clear, Theme.bg.opacity(0.55), Theme.bg], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 10) {
                // Retour à la page d'où l'on vient (recherche, accueil…), sinon à la liste des catégories.
                Button { if state.canGoBack { state.goBack() } else { state.category = nil } } label: {
                    Label(state.canGoBack ? L("Retour") : L("Catégories"), systemImage: "chevron.left")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                HStack(spacing: 18) {
                    if let avatar = art?.avatar.flatMap(URL.init(string:)) {
                        Color.clear.frame(width: 84, height: 84)
                            .overlay(RemoteImage(urls: [avatar], placeholder: .clear))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1.5))
                            .shadow(color: .black.opacity(0.5), radius: 10, y: 3)
                    }
                    Text(category.name)
                        .font(.system(size: 46, weight: .heavy))
                        .lineLimit(2)
                        .shadow(color: .black.opacity(0.6), radius: 10, y: 2)
                }
                HStack(spacing: 14) {
                    Text([category.tagline, art?.followers.map { Fmt.followers($0) }]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    if let channelID = category.channelID {
                        let following = subscriptions.isFollowing(channelID)
                        Button(following ? L("Abonné") : L("S'abonner")) { state.toggleFollow(id: channelID, name: category.name) }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .foregroundStyle(following ? Color.white : Color.black)
                            .background(following ? Color.white.opacity(0.16) : Color.white, in: Capsule())
                        IdeaButton(title: L("Chaînes similaires"), busy: state.similarLoading.contains(channelID)) {
                            Task { await state.loadSimilar(channelID: channelID, name: category.name, force: state.similarChannels[channelID] != nil) }
                        }
                        .help(L("Demander à Claude des chaînes proches de celle-ci"))
                    }
                }
            }
            .padding(.horizontal, 48)
            .padding(.bottom, 30)
        }
        .frame(height: 330)
        .clipped()
    }
}
