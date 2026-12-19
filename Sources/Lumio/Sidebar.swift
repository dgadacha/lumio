import SwiftUI

// Menu latéral : les pages de l'app, puis les chaînes suivies. Il se plie en une colonne d'icônes
// (bouton en tête du menu, ou ⌃⌘S) et retient son état d'un lancement à l'autre.
// Sous le lecteur il est rendu invisible, comme la barre du haut (voir RootView).

struct Sidebar: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var subscriptions: Subscriptions
    @EnvironmentObject var queue: PlayQueue
    @EnvironmentObject var history: WatchHistory
    @AppStorage("sidebarCollapsed") private var collapsed = false
    @AppStorage(TVMode.key) private var tvMode = false
    @AppStorage(RemoteControl.enabledKey) private var remoteEnabled = false

    static let expandedWidth: CGFloat = 240
    static let collapsedWidth: CGFloat = 76

    /// Nouvelles vidéos pas encore regardées, par chaîne suivie.
    private var newCounts: [String: Int] {
        guard !subscriptions.fresh.isEmpty else { return [:] }
        let seen = history.watched.union(history.entries.map(\.video.id))
        return subscriptions.fresh.compactMapValues { ids in
            let count = ids.filter { !seen.contains($0) }.count
            return count > 0 ? count : nil
        }
    }

    var body: some View {
        let news = newCounts
        VStack(alignment: .leading, spacing: 0) {
            // Les boutons de la fenêtre (fermer, réduire, agrandir) occupent le coin.
            Color.clear.frame(height: 46)

            HStack(spacing: 10) {
                Button { withAnimation(.easeOut(duration: 0.2)) { collapsed.toggle() } } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.dim)
                        .frame(width: 44, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(collapsed ? L("Déplier le menu (⌃⌘S)") : L("Plier le menu (⌃⌘S)"))

                if !collapsed {
                    Wordmark()
                        .onTapGesture { go(.home) }
                        .transition(.opacity)
                }
            }
            .padding(.leading, 16)
            .padding(.bottom, 14)

            VStack(spacing: 3) {
                link(L("Accueil"), "house.fill", .home)
                link(L("Mes abonnements"), "person.2.fill", .subscriptions, badge: news.values.reduce(0, +))
                    .contextMenu {
                        if !news.isEmpty { Button(L("Tout marquer comme vu")) { subscriptions.markAllSeen() } }
                    }
                link(L("Catégories"), "square.grid.2x2.fill", .categories)
                link(L("Films et séries"), "film.stack.fill", .local)
                link(L("Ma bibliothèque"), "books.vertical.fill", .library)
                link(L("Téléchargements"), "arrow.down.circle.fill", .downloads, badge: downloads.activeCount)
            }

            if !subscriptions.channels.isEmpty {
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                if !collapsed {
                    Text(L("CHAÎNES SUIVIES"))
                        .font(.system(size: 10, weight: .heavy))
                        .kerning(1.4)
                        .foregroundStyle(Theme.faint)
                        .lineLimit(1)
                        .padding(.leading, 28)
                        .padding(.bottom, 6)
                }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 2) {
                        if subscriptions.groups.isEmpty {
                            ForEach(subscriptions.channels) { channel in
                                channelLink(channel, news: news[channel.id] ?? 0)
                            }
                        } else {
                            // Rangées par catégorie, puis les chaînes hors catégorie.
                            ForEach(subscriptions.groups) { group in
                                let members = subscriptions.channels(in: group)
                                if !members.isEmpty {
                                    groupHeader(group.name)
                                    ForEach(members) { channelLink($0, news: news[$0.id] ?? 0) }
                                }
                            }
                            if !subscriptions.ungrouped.isEmpty {
                                groupHeader(L("Sans catégorie"))
                                ForEach(subscriptions.ungrouped) { channelLink($0, news: news[$0.id] ?? 0) }
                            }
                        }
                    }
                }
            } else {
                Spacer(minLength: 0)
            }

            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                .padding(.horizontal, 16).padding(.vertical, 8)
            Button { state.queueOpen = true } label: {
                SidebarRow(title: L("File d'attente"), selected: false, collapsed: collapsed, badge: queue.videos.count) {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(queue.videos.isEmpty ? Theme.dim : Theme.accent)
                }
            }
            .buttonStyle(.plain)
            .help(L("Vidéos à lire à la suite"))
            Button { state.remotePanelOpen = true } label: {
                SidebarRow(title: L("Télécommande"), selected: false, collapsed: collapsed, badge: 0) {
                    Image(systemName: "iphone.radiowaves.left.and.right")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(remoteEnabled ? Theme.accent : Theme.dim)
                }
            }
            .buttonStyle(.plain)
            .help(L("Piloter Lumio depuis un téléphone"))
            Button { TVMode.toggle() } label: {
                SidebarRow(title: tvMode ? L("Quitter le mode TV") : L("Mode TV"), selected: false, collapsed: collapsed, badge: 0) {
                    Image(systemName: tvMode ? "tv.fill" : "tv")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(tvMode ? Theme.accent : Theme.dim)
                }
            }
            .buttonStyle(.plain)
            .help(tvMode ? L("Revenir à l'affichage normal (⌃⌘T)") : L("Agrandir l'interface pour un téléviseur (⌃⌘T)"))
            link(L("Réglages"), "gearshape.fill", .settings)
                .padding(.bottom, 14)
        }
        .frame(width: collapsed ? Self.collapsedWidth : Self.expandedWidth, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(white: 0.055))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1) }
        .clipped()
        .task(id: subscriptions.channels.map(\.id)) {
            // Les avatars viennent du cache disque. Seules les chaînes nouvelles ou anciennes sont
            // redemandées, après le reste du démarrage.
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            for channel in subscriptions.channels {
                if Task.isCancelled { return }
                await state.loadChannelArt(id: channel.id)
            }
        }
    }

    /// Petit titre d'une catégorie d'abonnements ; un simple espace quand le menu est replié.
    @ViewBuilder private func groupHeader(_ name: String) -> some View {
        if collapsed {
            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 18, height: 1).padding(.vertical, 6)
        } else {
            Text(name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.dim)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 28)
                .padding(.top, 10)
                .padding(.bottom, 2)
        }
    }

    private func go(_ tab: AppState.Tab) {
        if tab == .categories { state.category = nil }
        state.localSeries = nil
        state.localMovie = nil
        state.queueOpen = false
        state.tab = tab
    }

    /// Une page de catégorie ouverte sur une chaîne suivie appartient à la chaîne, pas à « Catégories ».
    private var openChannelID: String? {
        guard state.tab == .categories, let id = state.category?.channelID, subscriptions.isFollowing(id) else { return nil }
        return id
    }

    private func link(_ title: String, _ symbol: String, _ tab: AppState.Tab, badge: Int = 0) -> some View {
        let selected = state.tab == tab && openChannelID == nil
        return Button { go(tab) } label: {
            SidebarRow(title: title, selected: selected, collapsed: collapsed, badge: badge) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(selected ? Color.white : Theme.dim)
            }
        }
        .buttonStyle(.plain)
        .help(collapsed ? title : "")
    }

    private func channelLink(_ channel: FollowedChannel, news: Int) -> some View {
        let hint = news == 0 ? "" : news == 1 ? L("1 nouvelle vidéo") : L("{0} nouvelles vidéos", news)
        return Button { state.openChannel(id: channel.id, name: channel.name) } label: {
            SidebarRow(title: channel.name, selected: openChannelID == channel.id, collapsed: collapsed, badge: news) {
                ChannelBadge(name: channel.name, channelID: channel.id, size: 24)
            }
        }
        .buttonStyle(.plain)
        .help(collapsed ? (hint.isEmpty ? channel.name : "\(channel.name) : \(hint)") : hint)
        .contextMenu {
            if news > 0 { Button(L("Marquer comme vu")) { subscriptions.markSeen(channel: channel.id) } }
            Button(L("Se désabonner de {0}", channel.name)) { state.toggleFollow(id: channel.id, name: channel.name) }
        }
    }
}

/// Une ligne du menu : icône, puis libellé et pastille quand le menu est déplié.
private struct SidebarRow<Icon: View>: View {
    let title: String
    let selected: Bool
    let collapsed: Bool
    let badge: Int
    @ViewBuilder var icon: Icon
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            icon
                .frame(width: 28, height: 24)
                .overlay(alignment: .topTrailing) {
                    if collapsed, badge > 0 {
                        Circle().fill(Theme.accent).frame(width: 8, height: 8).offset(x: 2, y: -1)
                    }
                }
            if !collapsed {
                Text(title)
                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected || hover ? Color.white : Theme.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(badge > 0 ? 0.85 : 1)
                Spacer(minLength: 4)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.accent, in: Capsule())
                }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, collapsed ? 12 : 10)
        .frame(height: 38)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(selected ? 0.12 : hover ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .leading) {
            if selected {
                Capsule().fill(Theme.accent).frame(width: 3, height: 18).offset(x: -1)
            }
        }
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}
