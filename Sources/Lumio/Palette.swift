import SwiftUI

// Palette de commandes (⌘K) : un seul champ pour aller à une page, une chaîne, une catégorie, un film
// ou une série du disque, une vidéo déjà croisée, ou lancer une recherche.

struct PaletteItem: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let subtitle: String
    let action: () -> Void
}

@MainActor
final class PaletteModel: ObservableObject {
    static let shared = PaletteModel()

    @Published var query = "" { didSet { refresh() } }
    @Published private(set) var items: [PaletteItem] = []
    @Published var selection = 0
    private weak var state: AppState?

    func reset(_ state: AppState) {
        self.state = state
        selection = 0
        query = ""
        refresh()
    }

    func move(_ step: Int) {
        guard !items.isEmpty else { return }
        selection = min(max(selection + step, 0), items.count - 1)
    }

    func run(_ index: Int? = nil) {
        let index = index ?? selection
        guard items.indices.contains(index) else { return }
        let item = items[index]
        state?.paletteOpen = false
        item.action()
    }

    /// Sans accents ni majuscules, pour que « evasion » trouve « Évasion ».
    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Lang.locale)
    }

    private func refresh() {
        guard let state else { return }
        let all = candidates(state)
        let words = Self.fold(query).split(separator: " ").map(String.init)
        var found: [(rank: Int, order: Int, item: PaletteItem)] = []
        if words.isEmpty {
            found = all.prefix(9).enumerated().map { (0, $0.offset, $0.element) }
        } else {
            for (order, item) in all.enumerated() {
                let title = Self.fold(item.title)
                guard words.allSatisfy({ title.contains($0) }) else { continue }
                let rank = title.hasPrefix(words[0]) ? 0 : (title.split(separator: " ").contains { $0.hasPrefix(words[0]) } ? 1 : 2)
                found.append((rank, order, item))
            }
            found.sort { ($0.rank, $0.order) < ($1.rank, $1.order) }
            found = Array(found.prefix(9))
        }
        var shown = found.map(\.item)
        let text = query.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty {
            shown.append(PaletteItem(id: "search", symbol: "magnifyingglass", title: L("Rechercher « {0} »", text), subtitle: "YouTube") {
                state.query = text
                state.runSearch()
            })
            if state.aiEnabled, !text.hasPrefix("http") {
                shown.append(PaletteItem(id: "smart-search", symbol: "sparkles", title: L("Demander à Claude « {0} »", text),
                                         subtitle: L("Recherche en langage naturel")) {
                    state.query = text
                    state.runSmartSearch()
                })
            }
        }
        items = shown
        selection = min(selection, max(shown.count - 1, 0))
        if !words.isEmpty { selection = 0 }
    }

    private func candidates(_ state: AppState) -> [PaletteItem] {
        var list: [PaletteItem] = []
        func page(_ title: String, _ symbol: String, _ tab: AppState.Tab) {
            list.append(PaletteItem(id: "page-\(title)", symbol: symbol, title: title, subtitle: L("Page")) {
                if tab == .categories { state.category = nil }
                state.detail = nil
                state.localSeries = nil
                state.localMovie = nil
                state.tab = tab
            })
        }
        page(L("Accueil"), "house.fill", .home)
        page(L("Mes abonnements"), "person.2.fill", .subscriptions)
        page(L("Catégories"), "square.grid.2x2.fill", .categories)
        page(L("Films et séries"), "film.stack.fill", .local)
        page(L("Ma bibliothèque"), "books.vertical.fill", .library)
        page(L("Téléchargements"), "arrow.down.circle.fill", .downloads)
        page(L("Réglages"), "gearshape.fill", .settings)
        list.append(PaletteItem(id: "edit-home", symbol: "slider.horizontal.3", title: L("Personnaliser l'accueil"), subtitle: L("Action")) {
            state.tab = .home
            state.editingHome = true
        })
        list.append(PaletteItem(id: "queue", symbol: "text.line.first.and.arrowtriangle.forward", title: L("File d'attente"), subtitle: L("Action")) {
            state.queueOpen = true
        })
        list.append(PaletteItem(id: "remote", symbol: "iphone.radiowaves.left.and.right", title: L("Télécommande sur le téléphone"), subtitle: L("Action")) {
            state.remotePanelOpen = true
        })
        list.append(PaletteItem(id: "tv-mode", symbol: "tv", title: TVMode.isOn ? L("Quitter le mode TV") : L("Passer en mode TV"), subtitle: L("Action")) {
            TVMode.toggle()
        })
        for search in state.recentSearches.prefix(4) {
            list.append(PaletteItem(id: "recent-\(search)", symbol: "clock.arrow.circlepath", title: search, subtitle: L("Recherche récente")) {
                state.query = search
                state.runSearch()
            })
        }
        for channel in state.subscriptions.channels {
            list.append(PaletteItem(id: "abo-\(channel.id)", symbol: "person.crop.circle.fill", title: channel.name, subtitle: L("Chaîne suivie")) {
                state.openChannel(id: channel.id, name: channel.name)
            })
        }
        for category in Category.all {
            list.append(PaletteItem(id: "cat-\(category.id)", symbol: category.symbol, title: category.name,
                                    subtitle: category.isChannel ? L("Chaîne") : L("Catégorie")) {
                state.detail = nil
                state.open(category)
            })
        }
        for series in state.local.catalog.series {
            list.append(PaletteItem(id: "serie-\(series.id)", symbol: "rectangle.stack.fill", title: series.title, subtitle: L("Série")) {
                state.detail = nil
                state.tab = .local
                state.localMovie = nil
                state.localSeries = series
            })
        }
        for movie in state.local.catalog.movies {
            list.append(PaletteItem(id: "film-\(movie.path)", symbol: "film.fill", title: movie.title, subtitle: L("Film")) {
                state.detail = nil
                state.tab = .local
                state.localSeries = nil
                state.localMovie = movie
            })
        }
        for item in state.library.items {
            list.append(PaletteItem(id: "lib-\(item.id)", symbol: "arrow.down.circle.fill", title: item.title,
                                    subtitle: [L("Hors ligne"), item.channel].compactMap { $0 }.joined(separator: " · ")) {
                state.play(item)
            })
        }
        var seen = Set(state.library.items.map(\.videoID))
        let known: [(String, [VideoSummary])] = [
            (L("À regarder plus tard"), state.watchLater.videos),
            (L("Vu récemment"), state.history.entries.map(\.video)),
            (L("Abonnements"), Array(state.subscriptions.feed.prefix(60))),
        ]
        for (label, videos) in known {
            for video in videos where seen.insert(video.id).inserted {
                list.append(PaletteItem(id: "video-\(video.id)", symbol: "play.rectangle.fill", title: video.title,
                                        subtitle: [label, video.channel].compactMap { $0 }.joined(separator: " · ")) {
                    state.localSeries = nil
                    state.localMovie = nil
                    state.detail = video
                })
            }
        }
        return list
    }
}

struct PaletteView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var model = PaletteModel.shared
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { state.paletteOpen = false }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim).font(.system(size: 16))
                    TextField(L("Aller à une page, une chaîne, un film, une vidéo…"), text: $model.query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 17))
                        .focused($focused)
                    Text("esc").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.faint)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.2)))
                }
                .padding(.horizontal, 18)
                .frame(height: 54)

                if !model.items.isEmpty {
                    Divider().overlay(Color.white.opacity(0.1))
                    VStack(spacing: 0) {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                            row(item, selected: index == model.selection)
                                .onHover { if $0 { model.selection = index } }
                                .onTapGesture { model.run(index) }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .frame(width: 620)
            .background(Color(white: 0.13))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.16)))
            .shadow(color: .black.opacity(0.7), radius: 40, y: 18)
            .padding(.top, 110)
        }
        .onAppear { focused = true }
    }

    private func row(_ item: PaletteItem, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 14))
                .foregroundStyle(selected ? Color.white : Theme.dim)
                .frame(width: 22)
            Text(item.title).font(.system(size: 14, weight: .medium)).lineLimit(1)
            Spacer(minLength: 12)
            Text(item.subtitle).font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1)
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(Color.white.opacity(selected ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 6))
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
    }
}
