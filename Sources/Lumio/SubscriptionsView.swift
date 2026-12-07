import SwiftUI

// Onglet « Mes abonnements » : les chaînes suivies en tête, puis leurs dernières vidéos rangées
// par date de sortie.

struct SubscriptionsView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var history: WatchHistory
    @EnvironmentObject var subscriptions: Subscriptions
    @AppStorage("subscriptionsUnseenOnly") private var unseenOnly = false

    private var subtitle: String {
        let count = subscriptions.channels.count
        guard count > 0 else { return "Suivez des chaînes pour retrouver ici leurs dernières vidéos." }
        return count == 1 ? "1 chaîne suivie" : "\(count) chaînes suivies"
    }

    private var videos: [VideoSummary] {
        unseenOnly ? subscriptions.feed.filter { !history.watched.contains($0.id) } : subscriptions.feed
    }

    /// Le fil découpé par ancienneté. Sans date connue, une seule tranche sans titre.
    private var groups: [(title: String, videos: [VideoSummary])] {
        let list = videos
        guard list.contains(where: { $0.publishedAt != nil }) else { return list.isEmpty ? [] : [("", list)] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let titles = ["Aujourd'hui", "Hier", "Cette semaine", "Ce mois-ci", "Plus ancien"]
        var buckets = Array(repeating: [VideoSummary](), count: titles.count)
        for video in list {
            guard let stamp = video.publishedAt else { buckets[4].append(video); continue }
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: stamp))
            let age = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            buckets[age <= 0 ? 0 : age == 1 ? 1 : age < 7 ? 2 : age < 31 ? 3 : 4].append(video)
        }
        return zip(titles, buckets).filter { !$0.1.isEmpty }.map { ($0.0, $0.1) }
    }

    var body: some View {
        let factory = CardFactory(state: state, library: library)
        PageScaffold(title: "Mes abonnements", subtitle: subtitle) {
            if subscriptions.channels.isEmpty {
                EmptyState(symbol: "person.2.fill", title: "Aucun abonnement",
                           message: "Abonnez-vous à une chaîne depuis la fiche d'une vidéo, sa page,\nou par un clic droit sur une carte.",
                           actionTitle: "Explorer les catégories") {
                    state.category = nil
                    state.tab = .categories
                }
            } else {
                channelStrip
                discover
                toolbar
                if subscriptions.feed.isEmpty {
                    if subscriptions.loading {
                        SkeletonGrid()
                    } else {
                        EmptyState(symbol: "wifi.exclamationmark", title: "Aucune vidéo pour l'instant",
                                   message: subscriptions.error ?? "Les dernières vidéos de vos chaînes n'ont pas pu être chargées.",
                                   actionTitle: "Réessayer") { refresh() }
                    }
                } else if videos.isEmpty {
                    EmptyState(symbol: "checkmark.circle", title: "Vous êtes à jour",
                               message: "Toutes les vidéos récentes de vos chaînes ont été vues.",
                               actionTitle: "Tout afficher") { unseenOnly = false }
                } else {
                    ForEach(groups, id: \.title) { group in
                        VStack(alignment: .leading, spacing: 14) {
                            if !group.title.isEmpty {
                                Text(group.title).font(.system(size: 19, weight: .bold))
                            }
                            CardGrid(cards: group.videos.map(factory.card))
                        }
                        .padding(.bottom, 10)
                    }
                }
            }
        }
        .task { await subscriptions.refresh(force: false) }
        .task(id: state.aiEnabled) { await state.loadDiscover(force: false) }
        .task(id: subscriptions.channels.map(\.id)) {
            // Les avatars arrivent un par un : une requête légère par chaîne, faite une seule fois.
            for channel in subscriptions.channels {
                if Task.isCancelled { return }
                await state.loadChannelArt(id: channel.id)
            }
        }
    }

    private func refresh() {
        Task { await subscriptions.refresh(force: true) }
    }

    /// Les chaînes suivies, en pastilles : un clic ouvre la page de la chaîne.
    private var channelStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 18) {
                ForEach(subscriptions.channels) { channel in
                    ChannelChip(channel: channel)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, -4)
    }

    /// Chaînes proposées par Claude d'après les abonnements ; absent tant que les suggestions sont désactivées.
    @ViewBuilder private var discover: some View {
        if state.aiEnabled {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text("Chaînes à découvrir").font(.system(size: 19, weight: .bold))
                    IdeaButton(title: state.discoverChannels.isEmpty ? "Suggérer des chaînes" : "Autres idées",
                               busy: state.discoverBusy) {
                        Task { await state.loadDiscover(force: true) }
                    }
                    .help("Demander à Claude des chaînes d'après vos abonnements")
                }
                if !state.discoverChannels.isEmpty {
                    ChannelIdeasRow(hits: state.discoverChannels.filter { !subscriptions.isFollowing($0.id) })
                } else if state.discoverBusy {
                    Text("Claude cherche des chaînes d'après vos abonnements, puis Lumio les vérifie sur YouTube…")
                        .font(.system(size: 13)).foregroundStyle(Theme.dim)
                } else if let error = state.discoverError {
                    Text(error).font(.system(size: 13)).foregroundStyle(Theme.dim)
                }
            }
            .padding(.vertical, 8)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            filterPill("Tout", selected: !unseenOnly) { unseenOnly = false }
            filterPill("Non vues", selected: unseenOnly) { unseenOnly = true }
            Spacer()
            Button(action: refresh) {
                HStack(spacing: 6) {
                    if subscriptions.loading {
                        ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 14, height: 14)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                    }
                    Text(subscriptions.loading ? "Actualisation…" : "Actualiser")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color.white.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(subscriptions.loading)
            .help("Recharger les dernières vidéos de vos chaînes")
        }
    }

    private func filterPill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .padding(.horizontal, 13).padding(.vertical, 6)
                .foregroundStyle(selected ? Color.black : Color.white)
                .background(selected ? Color.white : Color.white.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Pastille d'une chaîne suivie : avatar, nom, et le désabonnement au clic droit.
private struct ChannelChip: View {
    let channel: FollowedChannel
    @EnvironmentObject var state: AppState
    @State private var hover = false

    var body: some View {
        Button { state.openChannel(id: channel.id, name: channel.name) } label: {
            VStack(spacing: 8) {
                ChannelBadge(name: channel.name, channelID: channel.id, size: 68)
                    .keyFocusable(radius: 34) { state.openChannel(id: channel.id, name: channel.name) }
                    .overlay(Circle().stroke(Color.white.opacity(hover ? 0.9 : 0), lineWidth: 2))
                Text(channel.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hover ? Color.white : Theme.dim)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 88)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 && !FocusNav.shared.pointerParked }
        .help("Voir la chaîne \(channel.name)")
        .contextMenu {
            Button("Voir la chaîne") { state.openChannel(id: channel.id, name: channel.name) }
            Button("Se désabonner de \(channel.name)") { state.toggleFollow(id: channel.id, name: channel.name) }
        }
    }
}
