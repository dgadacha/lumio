import SwiftUI

// Chaînes à découvrir : Claude propose des noms de chaînes (proches d'une chaîne donnée, ou d'après
// les abonnements), et chaque nom est vérifié par une recherche YouTube. Un nom qui ne correspond
// à aucune vraie chaîne est écarté.

struct ChannelHit: Codable, Hashable, Identifiable {
    let id: String
    var name: String
    var avatar: String?
    var followers: Int?
    /// Pourquoi Claude la propose.
    var reason: String?
}

extension Engine {
    /// YouTube demande de prouver qu'on n'est pas un robot : inutile d'insister, il faut attendre.
    struct Throttled: Error {}

    /// Recherche de chaînes par nom ou mots-clés.
    static func searchChannels(_ query: String, limit: Int = 8) async throws -> [ChannelHit] {
        var parts = URLComponents(string: "https://www.youtube.com/results")
        // « sp » restreint la recherche aux chaînes.
        parts?.queryItems = [URLQueryItem(name: "search_query", value: query), URLQueryItem(name: "sp", value: "EgIQAg==")]
        guard let url = parts?.url?.absoluteString else { return [] }
        // La recherche de chaînes échoue parfois sans raison : un second essai suffit en général.
        // Un résultat vide sans erreur est une vraie réponse, on ne redemande pas.
        for _ in 0..<2 {
            guard let result = try? await run(["--flat-playlist", "-J", "--playlist-end", "\(limit)", "--no-warnings", url]) else { continue }
            if Engine.isBotCheck(result.err) { throw Throttled() }
            guard let root = try? JSONSerialization.jsonObject(with: result.out) as? [String: Any] else { continue }
            let hits = ((root["entries"] as? [[String: Any]]) ?? []).compactMap { entry -> ChannelHit? in
                guard let id = entry["id"] as? String, id.hasPrefix("UC"),
                      let name = (entry["channel"] as? String) ?? (entry["title"] as? String) else { return nil }
                var avatar = ((entry["thumbnails"] as? [[String: Any]]) ?? []).last?["url"] as? String
                if let raw = avatar, raw.hasPrefix("//") { avatar = "https:" + raw }
                let followers = (entry["channel_follower_count"] as? NSNumber)?.intValue
                return ChannelHit(id: id, name: name, avatar: avatar, followers: followers)
            }
            if !hits.isEmpty || !result.err.contains("ERROR") { return hits }
        }
        return []
    }

    /// La vraie chaîne derrière un nom proposé : même nom, et la plus suivie de ses homonymes.
    static func resolveChannel(named name: String) async throws -> ChannelHit? {
        func fold(_ text: String) -> String {
            text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
        }
        let hits = try await searchChannels(name)
        let wanted = fold(name)
        let same = hits.filter { fold($0.name) == wanted }.max { ($0.followers ?? 0) < ($1.followers ?? 0) }
        if let same, (same.followers ?? 0) >= 1000 { return same }
        // Nom approchant (« ARTE » pour « Arte Découverte ») : seulement le premier résultat, s'il est bien suivi.
        if let first = hits.first, (first.followers ?? 0) >= 10_000,
           fold(first.name).contains(wanted) || wanted.contains(fold(first.name)) { return first }
        return nil
    }
}

@MainActor
extension AppState {
    private struct IdeaCache: Codable {
        struct Similar: Codable { let date: Date; let hits: [ChannelHit] }
        struct Discover: Codable { let date: Date; let fingerprint: String; let hits: [ChannelHit] }
        var similar: [String: Similar] = [:]
        var discover: Discover?
    }

    private var ideaCacheFile: URL { Paths.support.appendingPathComponent("channel-ideas.json") }
    private var isTestRun: Bool { ProcessInfo.processInfo.environment["LUMIO_DEBUG"] != nil }

    private func readIdeaCache() -> IdeaCache {
        guard let data = try? Data(contentsOf: ideaCacheFile),
              let cache = try? JSONDecoder().decode(IdeaCache.self, from: data) else { return IdeaCache() }
        return cache
    }

    private func writeIdeaCache(_ change: (inout IdeaCache) -> Void) {
        // Sous le pilote de test, rien n'est écrit dans les données de l'utilisateur.
        guard !isTestRun else { return }
        var cache = readIdeaCache()
        change(&cache)
        if let data = try? JSONEncoder().encode(cache) { try? data.write(to: ideaCacheFile, options: .atomic) }
    }

    static let aiNeeded = L("Activez les suggestions par Claude dans Réglages → Accueil pour découvrir des chaînes.")

    /// Vérifie les noms proposés auprès de YouTube, quelques-uns à la fois, en gardant l'ordre de Claude.
    private func resolve(_ ideas: [ChannelIdea], excluding excluded: Set<String>) async -> [ChannelHit] {
        // Peu de recherches, deux à la fois : une rafale fait passer Lumio pour un robot aux yeux de YouTube.
        let ideas = Array(ideas.prefix(10))
        var found: [Int: ChannelHit] = [:]
        await withTaskGroup(of: (Int, ChannelHit?, Bool).self) { group in
            var next = 0
            var throttled = false
            func add() {
                guard !throttled, next < ideas.count else { return }
                let index = next, idea = ideas[next]
                next += 1
                group.addTask {
                    do {
                        var hit = try await Engine.resolveChannel(named: idea.name)
                        hit?.reason = idea.reason
                        return (index, hit, false)
                    } catch {
                        return (index, nil, true)
                    }
                }
            }
            for _ in 0..<2 { add() }
            for await (index, hit, blocked) in group {
                if blocked { throttled = true }
                if let hit { found[index] = hit }
                add()
            }
        }
        var seen = excluded
        return found.keys.sorted().compactMap { found[$0] }.filter { seen.insert($0.id).inserted }
    }

    /// Chaînes proches d'une chaîne. `names` court-circuite Claude sous le pilote de test.
    func loadSimilar(channelID: String, name: String, force: Bool, names: [String]? = nil) async {
        guard !similarLoading.contains(channelID) else { return }
        if !force, names == nil, let cached = readIdeaCache().similar[channelID],
           Date().timeIntervalSince(cached.date) < 30 * 86_400, !cached.hits.isEmpty {
            similarChannels[channelID] = cached.hits
            return
        }
        guard engine.path != nil else { similarErrors[channelID] = EngineError.missing.localizedDescription; return }
        guard names != nil || (aiEnabled && APIKeyStore.hasKey) else { similarErrors[channelID] = Self.aiNeeded; return }
        similarLoading.insert(channelID)
        similarErrors[channelID] = nil
        defer { similarLoading.remove(channelID) }
        do {
            let ideas: [ChannelIdea]
            if let names { ideas = names.map { ChannelIdea(name: $0, reason: "") } }
            else {
                // Les titres déjà chargés sur la page de la chaîne disent à Claude ce qu'on y regarde vraiment.
                let titles = categoryRows.first { $0.value.contains { $0.items.contains { $0.channelID == channelID } } }?
                    .value.flatMap(\.items).filter { $0.channelID == channelID }.map(\.title) ?? []
                ideas = try await ClaudeClient.channelIdeas(similarTo: name, titles: titles,
                                                            following: subscriptions.channels.map(\.name))
            }
            let hits = await resolve(ideas, excluding: [channelID])
            guard !hits.isEmpty else { similarErrors[channelID] = L("Aucune chaîne proche n'a été trouvée."); return }
            similarChannels[channelID] = hits
            writeIdeaCache { $0.similar[channelID] = .init(date: Date(), hits: hits) }
        } catch {
            similarErrors[channelID] = error.localizedDescription
        }
    }

    /// Range les abonnements en catégories avec Claude. Tant qu'il reste des chaînes hors catégorie, seules
    /// celles-ci sont rangées et le rangement fait à la main est conservé ; sinon tout est reclassé.
    func organizeSubscriptions() async {
        guard !organizing else { return }
        guard aiEnabled, APIKeyStore.hasKey else { show(toast: L("Activez les suggestions par Claude dans Réglages → Accueil pour ranger vos abonnements.")); return }
        let before = subscriptions.groups
        let loose = subscriptions.ungrouped
        let partial = !before.isEmpty && !loose.isEmpty
        let targets = partial ? loose : subscriptions.channels
        guard !targets.isEmpty else { return }
        organizing = true
        defer { organizing = false }
        var samples: [String: [String]] = [:]
        for video in subscriptions.feed { if let id = video.channelID { samples[id, default: []].append(video.title) } }
        do {
            let existing = partial ? before.map { group in (name: group.name, members: subscriptions.channels(in: group).map(\.name)) } : []
            let proposed = try await ClaudeClient.groupChannels(targets.map { (name: $0.name, samples: samples[$0.id] ?? []) }, existing: existing)
            var groups = partial ? before : []
            for item in proposed {
                let ids = item.members.map { targets[$0].id }
                if let index = groups.firstIndex(where: { $0.name.caseInsensitiveCompare(item.name) == .orderedSame }) {
                    groups[index].channelIDs += ids
                } else {
                    groups.append(ChannelGroup(name: item.name, channelIDs: ids))
                }
            }
            subscriptions.setGroups(groups)
            subscriptionGroup = ""
            let count = subscriptions.groups.count
            show(toast: partial ? (loose.count > 1 ? L("{0} chaînes rangées", loose.count) : L("{0} chaîne rangée", loose.count)) : L("Abonnements rangés en {0} catégories", count)) { [weak self] in
                self?.subscriptions.setGroups(before)
            }
        } catch {
            show(toast: L("Rangement impossible : {0}", error.localizedDescription))
        }
    }

    /// Chaînes à découvrir d'après les abonnements. Claude n'est rappelé que si les abonnements ont changé
    /// (au plus une fois par jour) ou sur demande : chaque appel est facturé sur la clé de l'utilisateur.
    func loadDiscover(force: Bool, names: [String]? = nil) async {
        let followed = subscriptions.channels
        guard !discoverBusy, !followed.isEmpty else { return }
        let fingerprint = followed.map(\.id).sorted().joined(separator: ",")
        if !force, names == nil, let cached = readIdeaCache().discover, !cached.hits.isEmpty {
            let age = Date().timeIntervalSince(cached.date)
            let ids = Set(followed.map(\.id))
            if discoverChannels.isEmpty { discoverChannels = cached.hits.filter { !ids.contains($0.id) } }
            if cached.fingerprint == fingerprint ? age < 14 * 86_400 : age < 86_400 { return }
        }
        guard engine.path != nil, names != nil || (aiEnabled && APIKeyStore.hasKey) else {
            if force { discoverError = Self.aiNeeded }
            return
        }
        // Une tentative, réussie ou non, vaut pour la journée : seul le bouton en relance une.
        let attemptKey = "discoverAttemptAt"
        if !force, names == nil, Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: attemptKey) < 86_400 { return }
        if !isTestRun { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: attemptKey) }
        discoverBusy = true
        discoverError = nil
        defer { discoverBusy = false }
        do {
            let ideas: [ChannelIdea]
            if let names { ideas = names.map { ChannelIdea(name: $0, reason: "") } }
            else {
                var samples: [String: [String]] = [:]
                for video in subscriptions.feed { if let channel = video.channel { samples[channel, default: []].append(video.title) } }
                ideas = try await ClaudeClient.channelIdeas(similarTo: nil, following: followed.map(\.name), samples: samples)
            }
            let hits = await resolve(ideas, excluding: Set(followed.map(\.id)))
            guard !hits.isEmpty else { discoverError = L("Aucune chaîne à proposer pour l'instant."); return }
            discoverChannels = hits
            writeIdeaCache { $0.discover = .init(date: Date(), fingerprint: fingerprint, hits: hits) }
            Task { await loadSimilarVideos(force: false) }
        } catch {
            discoverError = error.localizedDescription
        }
    }

    // MARK: Vidéos des chaînes proches, pour l'accueil

    private struct SimilarVideoCache: Codable {
        let date: Date
        let fingerprint: String
        let videos: [VideoSummary]
    }

    private var similarVideoFile: URL { Paths.support.appendingPathComponent("home-similar.json") }

    /// Les chaînes à découvrir déjà proposées par Claude et gardées sur le disque, moins celles suivies depuis.
    private func similarSources() -> [ChannelHit] {
        let followed = Set(subscriptions.channels.map(\.id))
        let hits = discoverChannels.isEmpty ? (readIdeaCache().discover?.hits ?? []) : discoverChannels
        return Array(hits.filter { !followed.contains($0.id) }.prefix(9))
    }

    func loadCachedSimilarVideos() {
        guard let data = try? Data(contentsOf: similarVideoFile),
              let cache = try? JSONDecoder().decode(SimilarVideoCache.self, from: data) else { return }
        similarVideos = cache.videos
    }

    /// Relit les dernières vidéos des chaînes proches des abonnements. Rien n'est demandé à Claude :
    /// les chaînes viennent de ses propositions déjà enregistrées, les vidéos de YouTube. Cache de 6 h.
    func loadSimilarVideos(force: Bool) async {
        let sources = similarSources()
        guard !sources.isEmpty else {
            if !similarVideos.isEmpty { similarVideos = [] }
            return
        }
        let fingerprint = sources.map(\.id).joined(separator: ",")
        if !force, let data = try? Data(contentsOf: similarVideoFile),
           let cache = try? JSONDecoder().decode(SimilarVideoCache.self, from: data),
           cache.fingerprint == fingerprint, Date().timeIntervalSince(cache.date) < 6 * 3600, !cache.videos.isEmpty {
            if similarVideos != cache.videos { similarVideos = cache.videos }
            return
        }
        guard engine.path != nil else { return }
        var perChannel: [String: [VideoSummary]] = [:]
        // Deux chaînes de front : une rafale fait passer Lumio pour un robot aux yeux de YouTube.
        for start in stride(from: 0, to: sources.count, by: 2) {
            await withTaskGroup(of: (String, [VideoSummary]).self) { group in
                for hit in sources[start..<min(start + 2, sources.count)] {
                    group.addTask {
                        let videos = (try? await Engine.channelVideos(FollowedChannel(id: hit.id, name: hit.name), limit: 4)) ?? []
                        return (hit.id, videos)
                    }
                }
                for await (id, videos) in group { perChannel[id] = videos }
            }
        }
        // Une vidéo de chaque chaîne à tour de rôle : aucune ne remplit la rangée à elle seule.
        var mixed: [VideoSummary] = []
        for round in 0..<4 {
            for hit in sources { if let list = perChannel[hit.id], round < list.count { mixed.append(list[round]) } }
        }
        guard !mixed.isEmpty else { return }
        similarVideos = mixed
        if !isTestRun, let data = try? JSONEncoder().encode(SimilarVideoCache(date: Date(), fingerprint: fingerprint, videos: mixed)) {
            try? data.write(to: similarVideoFile, options: .atomic)
        }
    }
}

// MARK: - Vues

/// Rangée de chaînes proposées, parcourable aux flèches.
struct ChannelIdeasRow: View {
    let hits: [ChannelHit]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(hits) { ChannelIdeaCard(hit: $0) }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, -4)
    }
}

struct ChannelIdeaCard: View {
    let hit: ChannelHit
    @EnvironmentObject var state: AppState
    @EnvironmentObject var subscriptions: Subscriptions
    @State private var hover = false

    var body: some View {
        let following = subscriptions.isFollowing(hit.id)
        VStack(spacing: 8) {
            Button { state.openChannel(id: hit.id, name: hit.name) } label: {
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(Theme.surface2)
                        Text(String(hit.name.prefix(1)).uppercased())
                            .font(.system(size: 32, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                        if let avatar = hit.avatar.flatMap(URL.init(string:)) {
                            RemoteImage(urls: [avatar], placeholder: .clear).clipShape(Circle())
                        }
                    }
                    .frame(width: 84, height: 84)
                    .keyFocusable(radius: 42) { state.openChannel(id: hit.id, name: hit.name) }
                    .overlay(Circle().stroke(Color.white.opacity(hover ? 0.9 : 0.2), lineWidth: hover ? 2 : 1))
                    Text(hit.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    if let followers = hit.followers, followers > 0 {
                        Text(Fmt.followers(followers))
                            .font(.system(size: 11)).foregroundStyle(Theme.dim)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hover = $0 && !FocusNav.shared.pointerParked }
            .help(hit.reason.flatMap { $0.isEmpty ? nil : $0 } ?? L("Voir la chaîne {0}", hit.name))

            Button(following ? L("Abonné") : L("S'abonner")) { state.toggleFollow(id: hit.id, name: hit.name) }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 11).padding(.vertical, 4)
                .foregroundStyle(following ? Color.white : Color.black)
                .background(following ? Color.white.opacity(0.16) : Color.white, in: Capsule())
                .keyFocusable(radius: 12) { state.toggleFollow(id: hit.id, name: hit.name) }

            if let reason = hit.reason, !reason.isEmpty {
                Text(reason)
                    .font(.system(size: 11)).foregroundStyle(Theme.dim)
                    .lineLimit(4)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(width: 150)
    }
}

/// Bouton discret à côté d'un titre de section (« Chaînes similaires », « Autres idées »).
struct IdeaButton: View {
    let title: String
    let busy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if busy {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 14, height: 14)
                } else {
                    Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold))
                }
                Text(title).font(.system(size: 12.5, weight: .semibold))
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color.white.opacity(0.14), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .keyFocusable(radius: 15, enabled: !busy, activate: action)
    }
}
