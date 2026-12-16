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
        guard count > 0 else { return L("Suivez des chaînes pour retrouver ici leurs dernières vidéos.") }
        return count == 1 ? L("1 chaîne suivie") : L("{0} chaînes suivies", count)
    }

    @State private var naming: NamingTarget?
    @State private var nameDraft = ""

    /// Ce que le champ de nom est en train de créer ou de renommer.
    private enum NamingTarget: Equatable {
        case new(channelID: String?)
        case rename(UUID)
    }

    /// Chaînes de la catégorie affichée (toutes, sans filtre).
    private var shownChannels: [FollowedChannel] {
        switch state.subscriptionGroup {
        case "": return subscriptions.channels
        case "none": return subscriptions.ungrouped
        default:
            guard let group = subscriptions.groups.first(where: { $0.id.uuidString == state.subscriptionGroup }) else { return subscriptions.channels }
            return subscriptions.channels(in: group)
        }
    }

    private var videos: [VideoSummary] {
        var list = subscriptions.feed
        if !state.subscriptionGroup.isEmpty {
            let ids = Set(shownChannels.map(\.id))
            list = list.filter { ids.contains($0.channelID ?? "") }
        }
        return unseenOnly ? list.filter { !history.watched.contains($0.id) } : list
    }

    /// Le fil découpé par ancienneté. Sans date connue, une seule tranche sans titre.
    private var groups: [(title: String, videos: [VideoSummary])] {
        let list = videos
        guard list.contains(where: { $0.publishedAt != nil }) else { return list.isEmpty ? [] : [("", list)] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let titles = [L("Aujourd'hui"), L("Hier"), L("Cette semaine"), L("Ce mois-ci"), L("Plus ancien")]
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
        PageScaffold(title: L("Mes abonnements"), subtitle: subtitle) {
            if subscriptions.channels.isEmpty {
                EmptyState(symbol: "person.2.fill", title: L("Aucun abonnement"),
                           message: L("Abonnez-vous à une chaîne depuis la fiche d'une vidéo, sa page,\nou par un clic droit sur une carte."),
                           actionTitle: L("Explorer les catégories")) {
                    state.category = nil
                    state.tab = .categories
                }
            } else {
                groupBar
                channelStrip
                if state.subscriptionGroup.isEmpty { discover }
                toolbar
                if subscriptions.feed.isEmpty {
                    if subscriptions.loading {
                        SkeletonGrid()
                    } else {
                        EmptyState(symbol: "wifi.exclamationmark", title: L("Aucune vidéo pour l'instant"),
                                   message: subscriptions.error ?? L("Les dernières vidéos de vos chaînes n'ont pas pu être chargées."),
                                   actionTitle: L("Réessayer")) { refresh() }
                    }
                } else if videos.isEmpty {
                    EmptyState(symbol: "checkmark.circle", title: L("Vous êtes à jour"),
                               message: L("Toutes les vidéos récentes de vos chaînes ont été vues."),
                               actionTitle: L("Tout afficher")) { unseenOnly = false }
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
                ForEach(shownChannels) { channel in
                    ChannelChip(channel: channel) {
                        nameDraft = ""
                        naming = .new(channelID: channel.id)
                    }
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
                    Text(L("Chaînes à découvrir")).font(.system(size: 19, weight: .bold))
                    IdeaButton(title: state.discoverChannels.isEmpty ? L("Suggérer des chaînes") : L("Autres idées"),
                               busy: state.discoverBusy) {
                        Task { await state.loadDiscover(force: true) }
                    }
                    .help(L("Demander à Claude des chaînes d'après vos abonnements"))
                }
                if !state.discoverChannels.isEmpty {
                    ChannelIdeasRow(hits: state.discoverChannels.filter { !subscriptions.isFollowing($0.id) })
                } else if state.discoverBusy {
                    Text(L("Claude cherche des chaînes d'après vos abonnements, puis Lumio les vérifie sur YouTube…"))
                        .font(.system(size: 13)).foregroundStyle(Theme.dim)
                } else if let error = state.discoverError {
                    Text(error).font(.system(size: 13)).foregroundStyle(Theme.dim)
                }
            }
            .padding(.vertical, 8)
        }
    }

    /// Catégories d'abonnements : un filtre par catégorie, leur gestion au clic droit, et le rangement par Claude.
    private var groupBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !subscriptions.groups.isEmpty {
                    Chip(label: L("Toutes"), detail: "\(subscriptions.channels.count)", selected: state.subscriptionGroup.isEmpty) {
                        state.subscriptionGroup = ""
                    }
                    ForEach(subscriptions.groups) { group in
                        Chip(label: group.name, detail: "\(subscriptions.channels(in: group).count)",
                             selected: state.subscriptionGroup == group.id.uuidString) {
                            state.subscriptionGroup = group.id.uuidString
                        }
                        .contextMenu {
                            Button(L("Renommer…")) { nameDraft = group.name; naming = .rename(group.id) }
                            Button(L("Déplacer vers la gauche")) { subscriptions.moveGroup(group.id, by: -1) }
                            Button(L("Déplacer vers la droite")) { subscriptions.moveGroup(group.id, by: 1) }
                            Divider()
                            Button(L("Supprimer la catégorie")) {
                                let before = subscriptions.groups
                                subscriptions.deleteGroup(group.id)
                                if state.subscriptionGroup == group.id.uuidString { state.subscriptionGroup = "" }
                                state.show(toast: L("Catégorie « {0} » supprimée", group.name)) { subscriptions.setGroups(before) }
                            }
                        }
                    }
                    if !subscriptions.ungrouped.isEmpty {
                        Chip(label: L("Sans catégorie"), detail: "\(subscriptions.ungrouped.count)", selected: state.subscriptionGroup == "none") {
                            state.subscriptionGroup = "none"
                        }
                    }
                }
                Chip(label: subscriptions.groups.isEmpty ? L("Créer une catégorie") : "+", selected: false) {
                    nameDraft = ""
                    naming = .new(channelID: nil)
                }
                .help(L("Nouvelle catégorie d'abonnements"))
                if state.aiEnabled {
                    IdeaButton(title: state.organizing ? L("Rangement…") : L("Ranger avec Claude"), busy: state.organizing) {
                        Task { await state.organizeSubscriptions() }
                    }
                    .help(subscriptions.groups.isEmpty || subscriptions.ungrouped.isEmpty
                          ? L("Claude répartit toutes vos chaînes en catégories")
                          : L("Claude range les chaînes sans catégorie, sans toucher aux autres"))
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, -4)
        .alert(naming.map { if case .rename = $0 { return L("Renommer la catégorie") } else { return L("Nouvelle catégorie") } } ?? "",
               isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField(L("Nom de la catégorie"), text: $nameDraft)
            Button(L("Annuler"), role: .cancel) { naming = nil }
            Button(L("OK")) {
                switch naming {
                case .rename(let id): subscriptions.renameGroup(id, to: nameDraft)
                case .new(let channelID):
                    if let id = subscriptions.addGroup(named: nameDraft), let channelID { subscriptions.move(channel: channelID, to: id) }
                case nil: break
                }
                naming = nil
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            filterPill(L("Tout"), selected: !unseenOnly) { unseenOnly = false }
            filterPill(L("Non vues"), selected: unseenOnly) { unseenOnly = true }
            Spacer()
            Button(action: refresh) {
                HStack(spacing: 6) {
                    if subscriptions.loading {
                        ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 14, height: 14)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                    }
                    Text(subscriptions.loading ? L("Actualisation…") : L("Actualiser"))
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color.white.opacity(0.1), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(subscriptions.loading)
            .help(L("Recharger les dernières vidéos de vos chaînes"))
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
    /// Demande un nom pour une nouvelle catégorie où ranger cette chaîne.
    var newGroup: () -> Void = {}
    @EnvironmentObject var state: AppState
    @EnvironmentObject var subscriptions: Subscriptions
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
        .help(L("Voir la chaîne {0}", channel.name))
        .contextMenu {
            Button(L("Voir la chaîne")) { state.openChannel(id: channel.id, name: channel.name) }
            let current = subscriptions.group(of: channel.id)
            Menu(L("Ranger dans")) {
                ForEach(subscriptions.groups) { group in
                    Button(group.id == current?.id ? "✓ \(group.name)" : group.name) { subscriptions.move(channel: channel.id, to: group.id) }
                }
                if !subscriptions.groups.isEmpty { Divider() }
                Button(L("Nouvelle catégorie…")) { newGroup() }
            }
            if let current {
                Button(L("Retirer de « {0} »", current.name)) { subscriptions.move(channel: channel.id, to: nil) }
            }
            Divider()
            Button(L("Se désabonner de {0}", channel.name)) { state.toggleFollow(id: channel.id, name: channel.name) }
        }
    }
}
