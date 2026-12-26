import SwiftUI

// MARK: - Carte

struct CardData: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let images: [URL]
    var duration: Double? = nil
    var badge: String? = nil
    var progress: Double? = nil
    var hoverSymbol = "info.circle.fill"
    /// Vue jusqu'au bout.
    var watched = false
    /// Ce que fait la barre d'espace sur la carte sélectionnée au clavier (à défaut, comme Entrée).
    var play: (() -> Void)? = nil
    /// Vidéo YouTube représentée, pour le menu contextuel (plus tard, abonnement).
    var video: VideoSummary? = nil
    let action: () -> Void
}

/// Menu contextuel d'une vidéo YouTube : la garder pour plus tard, suivre sa chaîne.
/// Les objets de l'app lui sont passés par la carte : le contenu d'un menu contextuel est présenté
/// hors de la hiérarchie des vues, et ne doit pas compter sur l'environnement.
struct VideoContextMenu: View {
    let video: VideoSummary
    let state: AppState
    @ObservedObject var watchLater: WatchLater
    @ObservedObject var subscriptions: Subscriptions
    @ObservedObject var history: WatchHistory

    var body: some View {
        Button { Task { await state.watch(video) } } label: { Label(L("Regarder"), systemImage: "play") }
        Button { history.setWatched(video.id, !history.watched.contains(video.id)) } label: {
            Label(history.watched.contains(video.id) ? L("Marquer comme non vue") : L("Marquer comme vue"),
                  systemImage: history.watched.contains(video.id) ? "eye.slash" : "eye")
        }
        Button { state.toggleLater(video) } label: {
            Label(watchLater.contains(video.id) ? L("Retirer de « À regarder plus tard »") : L("À regarder plus tard"),
                  systemImage: watchLater.contains(video.id) ? "bookmark.slash" : "bookmark")
        }
        Button { state.enqueue(video, next: true) } label: { Label(L("Lire juste après"), systemImage: "text.line.first.and.arrowtriangle.forward") }
        if state.queue.contains(video.id) {
            Button { state.dequeue(video) } label: { Label(L("Retirer de la file d'attente"), systemImage: "text.badge.minus") }
        } else {
            Button { state.enqueue(video) } label: { Label(L("Ajouter à la file d'attente"), systemImage: "text.badge.plus") }
        }
        if let channelID = video.channelID, let name = video.channel {
            Button { state.openChannel(id: channelID, name: name) } label: { Label(L("Voir la chaîne {0}", name), systemImage: "person.crop.rectangle.stack") }
            Button { state.toggleFollow(id: channelID, name: name) } label: {
                Label(subscriptions.isFollowing(channelID) ? L("Se désabonner de {0}", name) : L("S'abonner à {0}", name),
                      systemImage: subscriptions.isFollowing(channelID) ? "person.badge.minus" : "person.badge.plus")
            }
        }
    }
}

struct VideoCard: View {
    let data: CardData
    var width: CGFloat? = 264
    @EnvironmentObject var state: AppState
    @EnvironmentObject var watchLater: WatchLater
    @EnvironmentObject var queue: PlayQueue
    @EnvironmentObject var subscriptions: Subscriptions
    @EnvironmentObject var history: WatchHistory
    @ObservedObject private var preview = HoverPreview.shared
    @ObservedObject private var nav = FocusNav.shared
    @State private var hover = false
    /// Vrai après un court survol : les actions apparaissent et l'aperçu vidéo démarre.
    @State private var expanded = false
    @State private var expandTask: Task<Void, Never>?
    @State private var key = UUID()

    private var previewing: Bool { preview.activeKey == key && preview.playing }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            thumbnail
            VStack(alignment: .leading, spacing: 3) {
                Text(data.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                subtitle
            }
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
        }
        .frame(width: width)
        .contentShape(Rectangle())
        .onTapGesture { data.action() }
        .scaleEffect(hover ? 1.07 : 1, anchor: .center)
        .zIndex(hover ? 1 : 0)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: hover)
        .animation(.easeOut(duration: 0.18), value: expanded)
        .onHover { inside in
            // Parcours aux flèches en cours, pointeur immobile : la carte passée dessous reste au repos.
            let inside = inside && !nav.pointerParked
            hover = inside
            expandTask?.cancel()
            if inside {
                if !FocusNav.shared.remoteNavigating { FocusNav.shared.clear() }
                expandTask = Task {
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    guard !Task.isCancelled else { return }
                    expanded = true
                    if let video = data.video { preview.start(key: key, video: video, state: state) }
                }
            } else {
                expanded = false
                preview.stop(key: key)
            }
        }
        .onDisappear {
            expandTask?.cancel()
            preview.stop(key: key)
        }
        .onChange(of: nav.focused) {
            // La sélection part aux flèches : la carte restée sous le pointeur retombe au repos.
            guard hover, nav.pointerParked else { return }
            hover = false
            expanded = false
            expandTask?.cancel()
            preview.stop(key: key)
        }
        .onChange(of: preview.forcedVideoID) {
            guard let video = data.video, preview.forcedVideoID == video.id, preview.activeKey == nil else { return }
            hover = true
            expanded = true
            preview.start(key: key, video: video, state: state)
        }
        .contextMenu {
            if let video = data.video {
                VideoContextMenu(video: video, state: state, watchLater: watchLater, subscriptions: subscriptions, history: history)
            }
        }
    }

    private var thumbnail: some View {
        Color.clear
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay(RemoteImage(urls: data.images))
            .overlay {
                if preview.activeKey == key, let player = preview.player {
                    PreviewSurface(player: player)
                        .opacity(previewing ? 1 : 0)
                        .animation(.easeOut(duration: 0.3), value: previewing)
                        .allowsHitTesting(false)
                }
            }
            .overlay(Color.black.opacity(hover && !previewing ? 0.28 : 0))
            .overlay {
                // Sans action propre (carte de la bibliothèque), le symbole dit ce que fait le clic.
                if data.video == nil {
                    Image(systemName: data.hoverSymbol)
                        .font(.system(size: 38))
                        .foregroundStyle(.white)
                        .shadow(radius: 8)
                        .opacity(hover ? 1 : 0)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let duration = data.duration, duration > 0, !expanded {
                    Text(Fmt.duration(duration))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 3))
                        .padding(7)
                }
            }
            .overlay(alignment: .topLeading) {
                if let badge = data.badge {
                    Label(badge, systemImage: "arrow.down.circle.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 3))
                        .padding(7)
                }
            }
            .overlay(alignment: .topTrailing) {
                if data.watched {
                    Label(L("Vu"), systemImage: "checkmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 3))
                        .padding(7)
                }
            }
            .overlay(alignment: .topLeading) {
                // Aperçu demandé mais pas encore à l'image : YouTube prépare le flux.
                if preview.activeKey == key, !preview.playing, data.badge == nil {
                    ProgressView().controlSize(.small).padding(8)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if expanded, let video = data.video { actions(video) }
            }
            .overlay(alignment: .bottom) {
                if let progress = data.progress ?? (data.watched ? 1 : nil) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.3)
                            Theme.accent.frame(width: geo.size.width * progress)
                        }
                    }
                    .frame(height: 3)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .shadow(color: .black.opacity(hover ? 0.7 : 0), radius: 16, y: 8)
            .keyFocusable(activate: data.action, play: data.play)
    }

    /// Actions rapides, visibles après un court survol : regarder, garder pour plus tard, télécharger.
    private func actions(_ video: VideoSummary) -> some View {
        HStack(spacing: 7) {
            quick(state.streamLoading == video.id ? "hourglass" : "play.fill", L("Regarder"), filled: true) {
                Task { await state.watch(video) }
            }
            quick(watchLater.contains(video.id) ? "bookmark.fill" : "bookmark",
                  watchLater.contains(video.id) ? L("Retirer de « À regarder plus tard »") : L("À regarder plus tard")) {
                state.toggleLater(video)
            }
            quick(queue.contains(video.id) ? "text.badge.checkmark" : "text.badge.plus",
                  queue.contains(video.id) ? L("Retirer de la file d'attente") : L("Ajouter à la file d'attente")) {
                state.toggleQueue(video)
            }
            quick("arrow.down.to.line", L("Télécharger et infos")) { state.detail = video }
        }
        .padding(8)
        .transition(.opacity)
    }

    private func quick(_ symbol: String, _ help: String, filled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(filled ? Color.black : Color.white)
                .frame(width: 30, height: 30)
                .background(filled ? Color.white : Color.black.opacity(0.7), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(filled ? 0 : 0.6), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    /// Ligne sous le titre : le nom de la chaîne y est un lien vers sa page.
    @ViewBuilder
    private var subtitle: some View {
        if let video = data.video, let channelID = video.channelID, let channel = video.channel {
            HStack(spacing: 0) {
                Button { state.openChannel(id: channelID, name: channel) } label: {
                    Text(channel).underline(hover, color: Theme.dim)
                }
                .buttonStyle(.plain)
                .help(L("Voir la chaîne"))
                let views = Fmt.views(video.viewCount)
                if !views.isEmpty { Text(" · \(views)") }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.dim)
            .lineLimit(1)
        } else if !data.subtitle.isEmpty {
            Text(data.subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.dim)
                .lineLimit(1)
        }
    }
}

// MARK: - Rangée horizontale

struct Shelf: View {
    let title: String
    var subtitle: String? = nil
    var suggested = false
    let cards: [CardData]
    @State private var position: String?
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    if suggested {
                        Image(systemName: "sparkles").foregroundStyle(Theme.accent).font(.system(size: 15, weight: .bold))
                    }
                    Text(title).font(.system(size: 19, weight: .bold))
                }
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 12.5)).foregroundStyle(Theme.dim).lineLimit(2)
                }
            }
            .padding(.horizontal, 48)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(cards) { card in
                        VideoCard(data: card).id(card.id)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 48)
                .padding(.vertical, 14)
            }
            .scrollPosition(id: $position, anchor: .leading)
            .scrollClipDisabled()
            .overlay(alignment: .leading) { arrow("chevron.left", step: -4) }
            .overlay(alignment: .trailing) { arrow("chevron.right", step: 4) }
        }
        .onHover { hover = $0 && !FocusNav.shared.pointerParked }
    }

    private func arrow(_ symbol: String, step: Int) -> some View {
        Button {
            let current = cards.firstIndex { $0.id == position } ?? 0
            let target = min(max(current + step, 0), cards.count - 1)
            withAnimation(.easeInOut(duration: 0.45)) { position = cards[target].id }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 148)
                .background(Color.black.opacity(0.55))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(hover && cards.count > 4 ? 1 : 0)
        .animation(.easeOut(duration: 0.15), value: hover)
        .padding(.bottom, 58)
    }
}

// MARK: - Fabrique de cartes

@MainActor
struct CardFactory {
    let state: AppState
    let library: Library

    func card(_ video: VideoSummary) -> CardData {
        let owned = library.item(forVideo: video.id)
        return CardData(
            id: video.id,
            title: video.title,
            subtitle: video.subtitleLine,
            images: video.cardImages,
            duration: video.duration,
            badge: owned == nil ? nil : L("Hors ligne"),
            progress: owned?.progress ?? state.history.entry(for: video.id)?.progress,
            watched: owned?.watched == true || state.history.watched.contains(video.id),
            play: { Task { await state.watch(video) } },
            video: video,
            action: { state.detail = video }
        )
    }

    func card(_ item: LibraryItem) -> CardData {
        CardData(
            id: item.id.uuidString,
            title: item.title,
            subtitle: [item.channel, item.quality].compactMap { $0 }.joined(separator: " · "),
            images: item.images,
            duration: item.duration,
            progress: item.progress,
            hoverSymbol: item.playable ? "play.circle.fill" : "arrow.up.forward.app.fill",
            watched: item.watched == true,
            action: { state.play(item) }
        )
    }
}

// MARK: - Accueil

/// Rangée de l'accueil que l'utilisateur peut déplacer ou masquer.
struct HomeSection: Identifiable, Hashable {
    let id: String
    let title: String
}

struct HomeView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var history: WatchHistory
    @EnvironmentObject var local: LocalLibrary
    @EnvironmentObject var watchLater: WatchLater
    @EnvironmentObject var subscriptions: Subscriptions

    /// Rangées qui ont quelque chose à montrer, dans l'ordre d'origine.
    private var available: [HomeSection] {
        var list: [HomeSection] = []
        // En tête : ce qui a été regardé récemment, en streaming ou depuis la bibliothèque.
        if !history.entries.isEmpty || !library.continueWatching.isEmpty {
            list.append(HomeSection(id: "history", title: L("Reprendre la lecture")))
        }
        if !local.inProgress.isEmpty { list.append(HomeSection(id: "local-resume", title: L("Reprendre vos films et séries"))) }
        if !watchLater.videos.isEmpty { list.append(HomeSection(id: "later", title: L("À regarder plus tard"))) }
        let subs = subscriptionShelves
        if !subs.recent.isEmpty || (subscriptions.loading && subscriptions.feed.isEmpty) {
            list.append(HomeSection(id: "subs", title: L("Nouveau chez vos abonnements")))
        }
        if !subs.older.isEmpty { list.append(HomeSection(id: "subs-unwatched", title: L("Pas encore vues chez vos abonnements"))) }
        if !similarShelf.isEmpty { list.append(HomeSection(id: "similar", title: L("Proche de vos abonnements"))) }
        if !library.items.isEmpty { list.append(HomeSection(id: "offline", title: L("Disponibles hors ligne"))) }
        if state.aiEnabled, !state.aiRows.isEmpty || state.aiBusy || state.aiError != nil {
            list.append(HomeSection(id: "ai", title: L("Suggestions de Claude")))
        }
        list += state.rows.map { HomeSection(id: "row:\($0.title)", title: $0.title) }
        return list
    }

    /// Les mêmes, dans l'ordre choisi ; une rangée encore jamais classée garde sa place d'origine.
    /// Les rangées tirées des abonnements, plus récentes que l'ordre enregistré, suivent « Abonnements ».
    private var ordered: [HomeSection] {
        let saved = Dictionary(uniqueKeysWithValues: state.homeOrder.enumerated().map { ($0.element, Double($0.offset)) })
        let after: [String: Double] = ["subs-unwatched": 0.3, "similar": 0.6]
        func rank(_ id: String, _ offset: Int) -> Double {
            if let value = saved[id] { return value }
            if let step = after[id], let subs = saved["subs"] { return subs + step }
            return Double(10_000 + offset)
        }
        return available.enumerated()
            .sorted { (rank($0.element.id, $0.offset), $0.offset) < (rank($1.element.id, $1.offset), $1.offset) }
            .map(\.element)
    }

    /// Vidéos vues récemment en streaming et téléchargements commencés, du plus récent au plus ancien.
    /// Une vidéo présente des deux côtés n'apparaît qu'une fois, sous sa forme téléchargée.
    private func resumeCards(_ factory: CardFactory) -> [CardData] {
        let downloaded = library.continueWatching
        let owned = Set(downloaded.map(\.videoID))
        var dated: [(date: Date, card: CardData)] = downloaded.map { ($0.lastPlayedAt ?? .distantPast, factory.card($0)) }
        dated += history.entries.filter { !owned.contains($0.video.id) }.map { ($0.date, factory.card($0.video)) }
        return dated.sorted { $0.date > $1.date }.prefix(24).map(\.card)
    }

    private var seenVideos: Set<String> {
        history.watched.union(history.entries.map(\.video.id))
    }

    /// Le fil des abonnements, sans ce qui a déjà été regardé : d'un côté les vidéos des deux
    /// dernières semaines, de la plus récente à la plus ancienne ; de l'autre les plus anciennes,
    /// une chaîne à tour de rôle pour qu'aucune ne remplisse la rangée à elle seule.
    private var subscriptionShelves: (recent: [VideoSummary], older: [VideoSummary]) {
        let seen = seenVideos
        let limit = Date().timeIntervalSince1970 - 14 * 86_400
        var recent: [VideoSummary] = []
        var perChannel: [String: [VideoSummary]] = [:]
        var channelOrder: [String] = []
        for video in subscriptions.feed where !seen.contains(video.id) {
            if let date = video.publishedAt, date >= limit {
                recent.append(video)
            } else {
                let key = video.channelID ?? video.channel ?? ""
                if perChannel[key] == nil { channelOrder.append(key) }
                perChannel[key, default: []].append(video)
            }
        }
        var older: [VideoSummary] = []
        var round = 0
        while older.count < 24 {
            let batch = channelOrder.compactMap { key -> VideoSummary? in
                guard let list = perChannel[key], round < list.count else { return nil }
                return list[round]
            }
            if batch.isEmpty { break }
            older += batch
            round += 1
        }
        return (Array(recent.prefix(24)), Array(older.prefix(24)))
    }

    /// Vidéos de chaînes proches des abonnements, sans celles déjà vues ni celles des chaînes suivies depuis.
    private var similarShelf: [VideoSummary] {
        guard state.aiEnabled, !state.similarVideos.isEmpty else { return [] }
        let seen = seenVideos
        return state.similarVideos.filter { !seen.contains($0.id) && !subscriptions.isFollowing($0.channelID) }
    }

    var body: some View {
        let sections = ordered
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                if let featured = state.featured {
                    HeroView(video: featured)
                } else {
                    Color.clear.frame(height: 90)
                }

                if state.engineChecked, state.engine.path == nil || state.engine.outdated {
                    EngineBanner().padding(.horizontal, 48)
                }

                ForEach(sections.filter { !state.homeHidden.contains($0.id) }) { section in
                    sectionView(section.id)
                }

                if state.loadingHome {
                    // Rangées fantômes pendant le chargement : la page garde sa forme, rien ne saute.
                    ForEach(0..<(state.rows.isEmpty ? 3 : 1), id: \.self) { _ in SkeletonShelf() }
                } else if state.rows.isEmpty, let error = state.homeError {
                    EmptyState(
                        symbol: "wifi.slash",
                        title: L("Catalogue indisponible"),
                        message: L("{0}\nVos vidéos téléchargées restent accessibles dans Ma bibliothèque.", error),
                        actionTitle: L("Réessayer")
                    ) { Task { await state.loadHome(force: true) } }
                }

                if !sections.isEmpty {
                    Button { state.editingHome = true } label: {
                        Label(L("Personnaliser l'accueil"), systemImage: "slider.horizontal.3")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Theme.dim)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Color.white.opacity(0.07), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                }
            }
            .padding(.bottom, 60)
            .scrollMemory("home")
        }
        .sheet(isPresented: $state.editingHome) {
            HomeEditor(sections: sections)
        }
    }

    @ViewBuilder
    private func sectionView(_ id: String) -> some View {
        let factory = CardFactory(state: state, library: library)
        switch id {
        case "local-resume":
            LocalResumeShelf()
        case "later":
            Shelf(title: L("À regarder plus tard"), cards: watchLater.videos.map(factory.card))
        case "subs":
            let recent = subscriptionShelves.recent
            if !recent.isEmpty {
                Shelf(title: L("Nouveau chez vos abonnements"),
                      subtitle: L("Les vidéos des deux dernières semaines que vous n'avez pas encore regardées"),
                      cards: recent.map(factory.card))
            } else {
                SkeletonShelf()
            }
        case "subs-unwatched":
            Shelf(title: L("Pas encore vues chez vos abonnements"),
                  subtitle: L("Des vidéos plus anciennes des chaînes que vous suivez"),
                  cards: subscriptionShelves.older.map(factory.card))
        case "similar":
            Shelf(title: L("Proche de vos abonnements"),
                  subtitle: L("Les dernières vidéos de chaînes qui ressemblent à celles que vous suivez"),
                  suggested: true, cards: similarShelf.map(factory.card))
        case "history":
            Shelf(title: L("Reprendre la lecture"), cards: resumeCards(factory))
        case "offline":
            Shelf(title: L("Disponibles hors ligne"), cards: library.items.prefix(20).map(factory.card))
        case "ai":
            ForEach(state.aiRows) { row in
                Shelf(title: row.title, subtitle: row.reason, suggested: true, cards: row.items.map(factory.card))
            }
            if state.aiBusy {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(L("Claude prépare vos suggestions…")).font(.system(size: 13)).foregroundStyle(Theme.dim)
                }
                .padding(.horizontal, 48)
            } else if let error = state.aiError {
                Label(error, systemImage: "sparkles")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.dim)
                    .padding(.horizontal, 48)
            }
        default:
            if let row = state.rows.first(where: { "row:\($0.title)" == id }) {
                Shelf(title: row.title, cards: row.items.map(factory.card))
            }
        }
    }
}

/// Réglage de l'accueil : glisser pour réordonner, l'œil pour masquer.
struct HomeEditor: View {
    @EnvironmentObject var state: AppState
    @State var sections: [HomeSection]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Personnaliser l'accueil")).font(.system(size: 19, weight: .bold))
                Text(L("Faites glisser une rangée pour la déplacer, cliquez sur l'œil pour la masquer."))
                    .font(.system(size: 12.5)).foregroundStyle(Theme.dim)
            }
            List {
                ForEach(sections) { section in
                    let hidden = state.homeHidden.contains(section.id)
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal").foregroundStyle(Theme.faint)
                        Text(section.title).font(.system(size: 13.5)).opacity(hidden ? 0.45 : 1).lineLimit(1)
                        Spacer()
                        Button {
                            if hidden { state.homeHidden.remove(section.id) } else { state.homeHidden.insert(section.id) }
                        } label: {
                            Image(systemName: hidden ? "eye.slash" : "eye").foregroundStyle(hidden ? Theme.faint : .white)
                                .frame(width: 28, height: 22).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(hidden ? L("Afficher") : L("Masquer"))
                    }
                    .padding(.vertical, 3)
                }
                .onMove { from, to in
                    sections.move(fromOffsets: from, toOffset: to)
                    state.homeOrder = sections.map(\.id)
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .frame(minHeight: 320)
            HStack {
                Button(L("Rétablir l'ordre d'origine")) {
                    state.homeOrder = []
                    state.homeHidden = []
                    state.editingHome = false
                }
                Spacer()
                Button(L("Terminé##bouton")) { state.editingHome = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 460, height: 520)
        .background(Theme.surface)
        .preferredColorScheme(.dark)
    }
}

/// Films et séries du disque en cours de lecture : un clic reprend là où l'on s'était arrêté.
struct LocalResumeShelf: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var local: LocalLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("Reprendre vos films et séries"))
                .font(.system(size: 19, weight: .bold))
                .padding(.horizontal, 48)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(local.inProgress.prefix(12), id: \.path) { row in
                        LocalCard(path: row.path, title: row.title, subtitle: row.detail, progress: row.position.progress,
                                  symbol: "play.circle.fill") { Task { await state.playLocal(path: row.path) } }
                            .frame(width: 264)
                    }
                }
                .padding(.horizontal, 48)
                .padding(.vertical, 14)
            }
            .scrollClipDisabled()
        }
    }
}

struct HeroView: View {
    let video: VideoSummary
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urls: video.heroImages)
            LinearGradient(colors: [.black.opacity(0.88), .black.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
            LinearGradient(colors: [.clear, Theme.bg.opacity(0.6), Theme.bg], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Text(L("À LA UNE"))
                        .font(.system(size: 11.5, weight: .heavy))
                        .kerning(3)
                        .foregroundStyle(Theme.accent)
                    if let reason = state.featuredReason, state.featured?.id == video.id {
                        Text(reason)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1)
                    }
                }
                Text(video.title)
                    .font(.system(size: 42, weight: .heavy))
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .shadow(color: .black.opacity(0.6), radius: 10, y: 2)
                Text([video.channel, Fmt.longDuration(video.duration), Fmt.views(video.viewCount)]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  "))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))

                HStack(spacing: 12) {
                    if let owned = library.item(forVideo: video.id) {
                        Button { state.play(owned) } label: {
                            Label(L("Lecture##bouton"), systemImage: "play.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    } else {
                        WatchButton(video: video)
                    }
                    Button { state.detail = video } label: {
                        Label(L("Télécharger et infos"), systemImage: "arrow.down.to.line")
                    }
                    .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.24), text: .white))
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(.horizontal, 48)
            .padding(.bottom, 54)
        }
        .frame(height: 540)
        .clipped()
    }
}

/// Bouton « Regarder » : prépare le flux puis ouvre le lecteur, sans rien télécharger.
struct WatchButton: View {
    let video: VideoSummary
    @EnvironmentObject var state: AppState
    @EnvironmentObject var history: WatchHistory

    var body: some View {
        let loading = state.streamLoading == video.id
        let resume = history.entry(for: video.id)?.progress != nil
        Button { Task { await state.watch(video) } } label: {
            HStack(spacing: 8) {
                if loading {
                    ProgressView().controlSize(.small).tint(.black)
                } else {
                    Image(systemName: "play.fill")
                }
                Text(loading ? L("Préparation…") : (resume ? L("Reprendre") : L("Regarder")))
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(state.streamLoading != nil || state.engine.path == nil)
    }
}

struct EngineBanner: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow).font(.system(size: 20))
            VStack(alignment: .leading, spacing: 3) {
                Text(state.engine.path == nil ? L("Moteur de téléchargement absent") : L("Moteur de téléchargement ancien ({0})", state.engine.version ?? "?"))
                    .font(.system(size: 14, weight: .bold))
                Text(state.engineBusy ? state.engineLog : L("YouTube évolue souvent : sans un moteur récent, les téléchargements échouent."))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.dim)
                    .lineLimit(1)
            }
            Spacer()
            if state.engineBusy {
                ProgressView().controlSize(.small)
            } else {
                Button(state.engine.path == nil ? L("Installer") : L("Mettre à jour")) { state.updateEngine() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.yellow.opacity(0.35)))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 44)).foregroundStyle(Theme.faint)
            Text(title).font(.system(size: 20, weight: .bold))
            Text(message)
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.dim)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            if let actionTitle {
                Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle()).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }
}

// MARK: - Grille

struct CardGrid: View {
    let cards: [CardData]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 320), spacing: 14)], alignment: .leading, spacing: 26) {
            ForEach(cards) { card in
                VideoCard(data: card, width: nil)
            }
        }
    }
}

struct PageScaffold<Content: View>: View {
    let title: String
    var subtitle: String = ""
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 30, weight: .heavy))
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.system(size: 13.5)).foregroundStyle(Theme.dim)
                    }
                }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 48)
            .padding(.top, 96)
            .padding(.bottom, 60)
            .scrollMemory("page-\(title)")
        }
    }
}

// MARK: - Recherche

struct SearchView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library

    var body: some View {
        let factory = CardFactory(state: state, library: library)
        PageScaffold(
            title: state.searchedQuery.isEmpty ? L("Recherche") : L("Résultats pour « {0} »", state.searchedQuery),
            subtitle: state.searching ? "" : (state.results.isEmpty ? "" : L("{0} vidéos", state.results.count))
        ) {
            // Ce que Claude a compris, ou le bouton pour lui confier la phrase tapée.
            if let smart = state.smartSearch {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                    Text(L("Compris : {0}", smart.summary)).font(.system(size: 13, weight: .medium))
                }
            } else if state.aiEnabled, !state.searching, !state.searchedQuery.isEmpty, !state.searchedQuery.hasPrefix("http") {
                IdeaButton(title: L("Demander à Claude"), busy: false) {
                    state.query = state.searchedQuery
                    state.runSmartSearch()
                }
                .help(L("Laisser Claude traduire cette phrase en mots-clés et en filtres de durée et de date"))
            }
            if let note = state.smartNote {
                Text(note).font(.system(size: 12.5)).foregroundStyle(Theme.dim)
            }
            if state.searching {
                SkeletonGrid()
            } else if let error = state.searchError {
                EmptyState(symbol: "exclamationmark.magnifyingglass", title: L("Recherche impossible"), message: error,
                           actionTitle: L("Réessayer")) { state.runSearch() }
            } else if state.results.isEmpty {
                EmptyState(symbol: "magnifyingglass", title: L("Aucun résultat"),
                           message: L("Essayez d'autres mots-clés, ou collez le lien d'une vidéo, d'une playlist ou d'une chaîne."))
            } else {
                CardGrid(cards: state.results.map(factory.card))
            }
        }
    }
}

// MARK: - Bibliothèque

struct LibraryView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @State private var filter: MediaKind?

    private var shown: [LibraryItem] {
        library.items.filter { filter == nil || $0.kind == filter }
    }

    var body: some View {
        PageScaffold(
            title: L("Ma bibliothèque"),
            subtitle: library.items.isEmpty ? "" : L("{0} titres hors ligne · {1}", library.items.count, Fmt.bytes(library.totalSize))
        ) {
            if library.items.isEmpty {
                EmptyState(symbol: "film.stack", title: L("Rien à regarder hors ligne pour l'instant"),
                           message: L("Les vidéos que vous téléchargez apparaissent ici et se lisent sans connexion."),
                           actionTitle: L("Parcourir le catalogue")) { state.tab = .home }
            } else {
                HStack(spacing: 8) {
                    Chip(label: L("Tout"), selected: filter == nil) { filter = nil }
                    Chip(label: L("Vidéos"), selected: filter == .video) { filter = .video }
                    Chip(label: L("Audio"), selected: filter == .audio) { filter = .audio }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 320), spacing: 14)], alignment: .leading, spacing: 26) {
                    ForEach(shown) { item in
                        VideoCard(data: CardFactory(state: state, library: library).card(item), width: nil)
                            .contextMenu {
                                Button(item.playable ? L("Lire") : L("Ouvrir dans le lecteur par défaut")) { state.play(item) }
                                Button(L("Afficher dans le Finder")) {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.mediaURL])
                                }
                                Divider()
                                Button(L("Mettre à la corbeille"), role: .destructive) { state.deleteFromLibrary(item) }
                            }
                    }
                }
            }
        }
    }
}

// MARK: - Téléchargements

struct DownloadsView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var downloads: DownloadManager

    var body: some View {
        PageScaffold(title: L("Téléchargements"), subtitle: L("Enregistrés dans {0}", Paths.downloads.path)) {
            if downloads.jobs.isEmpty {
                EmptyState(symbol: "arrow.down.circle", title: L("Aucun téléchargement en cours"),
                           message: L("Ouvrez la fiche d'une vidéo pour choisir le format, la résolution et les sous-titres."))
            } else {
                if downloads.jobs.contains(where: { !$0.isActive }) {
                    Button(L("Effacer les téléchargements terminés")) { downloads.clearFinished() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.dim)
                }
                VStack(spacing: 10) {
                    ForEach(downloads.jobs) { job in
                        DownloadRow(job: job)
                    }
                }
            }
        }
    }
}

struct DownloadRow: View {
    @ObservedObject var job: DownloadJob
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var downloads: DownloadManager

    private var statusColor: Color {
        switch job.state {
        case .failed: return .red
        case .done: return .green
        default: return Theme.dim
        }
    }

    private var statusText: String {
        switch job.state {
        case .failed(let message): return message
        case .running:
            var parts = [L("{0} %", Int(job.fraction * 100))]
            if let speed = job.speed, speed > 0 { parts.append(Fmt.bytes(Int64(speed)) + "/s") }
            if let eta = job.eta, eta > 0 { parts.append(L("reste {0}", Fmt.longDuration(eta))) }
            return parts.joined(separator: " · ")
        default: return job.stage
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            Color.clear
                .frame(width: 150, height: 84)
                .overlay(RemoteImage(urls: job.video.cardImages))
                .clipShape(RoundedRectangle(cornerRadius: 5))

            VStack(alignment: .leading, spacing: 7) {
                Text(job.video.title).font(.system(size: 14.5, weight: .semibold)).lineLimit(1)
                Text([job.video.channel, job.options.qualityLabel, job.options.clipLabel, Fmt.bytes(job.expectedBytes)]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
                if job.isActive {
                    if job.state == .finishing || job.state == .queued || job.fraction == 0 {
                        ProgressView().progressViewStyle(.linear).tint(Theme.accent)
                    } else {
                        ProgressView(value: job.fraction).tint(Theme.accent)
                    }
                }
                Text(job.state == .running && job.fraction == 0 ? job.stage : statusText)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(statusColor)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            if job.isActive {
                IconButton(symbol: "xmark") { downloads.cancel(job) }
            } else if job.state == .done, let item = library.item(inFolder: job.folder.path) {
                IconButton(symbol: "folder") { NSWorkspace.shared.activateFileViewerSelecting([item.mediaURL]) }
                    .help(L("Afficher dans le Finder"))
                Button { state.play(item) } label: { Label(L("Lire"), systemImage: "play.fill") }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
        .contextMenu {
            if job.state == .done, let item = library.item(inFolder: job.folder.path) {
                Button(L("Afficher dans le Finder")) { NSWorkspace.shared.activateFileViewerSelecting([item.mediaURL]) }
            }
        }
    }
}
