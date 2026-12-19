import SwiftUI

// Listes tenues par l'utilisateur : vidéos à regarder plus tard, chaînes suivies.
// Chacune a son propre fichier de données, pour ne jamais risquer ceux de la bibliothèque.

/// Vrai sous le pilote de test : aucune liste n'est alors écrite sur disque.
private var isTestRun: Bool { ProcessInfo.processInfo.environment["LUMIO_DEBUG"] != nil }

// MARK: - À regarder plus tard

@MainActor
final class WatchLater: ObservableObject {
    @Published private(set) var videos: [VideoSummary] = []
    private let file = Paths.support.appendingPathComponent("watch-later.json")

    init() {
        guard let data = try? Data(contentsOf: file),
              let decoded = try? JSONDecoder().decode([VideoSummary].self, from: data) else { return }
        videos = decoded
    }

    private func save() {
        guard !isTestRun, let data = try? JSONEncoder().encode(videos) else { return }
        try? data.write(to: file, options: .atomic)
    }

    func contains(_ id: String) -> Bool { videos.contains { $0.id == id } }

    func toggle(_ video: VideoSummary) {
        if contains(video.id) {
            videos.removeAll { $0.id == video.id }
        } else {
            videos.insert(video, at: 0)
        }
        save()
    }

    func remove(_ id: String) {
        guard contains(id) else { return }
        videos.removeAll { $0.id == id }
        save()
    }

    /// Remet une vidéo à la place qu'elle occupait (annulation d'un retrait).
    func insert(_ video: VideoSummary, at index: Int) {
        guard !contains(video.id) else { return }
        videos.insert(video, at: min(max(index, 0), videos.count))
        save()
    }
}

// MARK: - File d'attente

/// Vidéos à lire à la suite, dans l'ordre choisi. La tête de file passe avant toute autre suite
/// proposée par le lecteur, et quitte la file dès qu'elle démarre.
@MainActor
final class PlayQueue: ObservableObject {
    @Published private(set) var videos: [VideoSummary] = []
    private let file = Paths.support.appendingPathComponent("queue.json")

    init() {
        guard let data = try? Data(contentsOf: file),
              let decoded = try? JSONDecoder().decode([VideoSummary].self, from: data) else { return }
        videos = decoded
    }

    private func save() {
        guard !isTestRun, let data = try? JSONEncoder().encode(videos) else { return }
        try? data.write(to: file, options: .atomic)
    }

    func contains(_ id: String) -> Bool { videos.contains { $0.id == id } }

    /// Ajoute en fin de file, ou juste en tête (`next`). Une vidéo déjà présente est déplacée, pas doublée.
    func add(_ video: VideoSummary, next: Bool = false) {
        videos.removeAll { $0.id == video.id }
        if next { videos.insert(video, at: 0) } else { videos.append(video) }
        save()
    }

    func insert(_ video: VideoSummary, at index: Int) {
        guard !contains(video.id) else { return }
        videos.insert(video, at: min(max(index, 0), videos.count))
        save()
    }

    func remove(_ id: String) {
        guard contains(id) else { return }
        videos.removeAll { $0.id == id }
        save()
    }

    /// Monte (-1) ou descend (+1) une vidéo d'un rang.
    func move(_ id: String, by step: Int) {
        guard let index = videos.firstIndex(where: { $0.id == id }) else { return }
        let target = index + step
        guard videos.indices.contains(target) else { return }
        videos.swapAt(index, target)
        save()
    }

    func restore(_ list: [VideoSummary]) {
        videos = list
        save()
    }

    func clear() {
        guard !videos.isEmpty else { return }
        videos = []
        save()
    }
}

// MARK: - Abonnements

struct FollowedChannel: Codable, Hashable, Identifiable {
    /// Identifiant stable de la chaîne chez YouTube (commence par « UC »).
    let id: String
    var name: String

    var videosURL: String { "https://www.youtube.com/channel/\(id)/videos" }
}

/// Catégorie d'abonnements créée par l'utilisateur (« Jeux vidéo », « Sciences »…). Une chaîne n'est que dans une seule.
struct ChannelGroup: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var channelIDs: [String]
}

@MainActor
final class Subscriptions: ObservableObject {
    @Published private(set) var channels: [FollowedChannel] = []
    /// Catégories, dans l'ordre choisi par l'utilisateur.
    @Published private(set) var groups: [ChannelGroup] = []
    private let groupsFile = Paths.support.appendingPathComponent("subscription-groups.json")
    /// Dernières vidéos des chaînes suivies, de la plus récente à la plus ancienne.
    @Published private(set) var feed: [VideoSummary] = []
    @Published private(set) var loading = false
    @Published private(set) var error: String?

    private let file = Paths.support.appendingPathComponent("subscriptions.json")
    private let feedFile = Paths.support.appendingPathComponent("subscriptions-feed.json")
    private var feedDate: Date?

    /// Vidéos nouvelles par chaîne : celles du fil apparues depuis la dernière visite de la chaîne.
    /// Le menu en tire ses pastilles, après avoir retiré celles déjà regardées.
    @Published private(set) var fresh: [String: [String]] = [:]
    /// Vidéos déjà connues, par chaîne. Une chaîne absente n'a pas encore de point de départ :
    /// tout son fil est alors tenu pour connu, pour qu'un abonnement ne s'allume pas d'un coup.
    private var known: [String: Set<String>] = [:]
    private let knownFile = Paths.support.appendingPathComponent("subscriptions-known.json")
    /// Une demande de rechargement est arrivée pendant qu'un autre était en cours.
    private var refreshAgain = false

    private struct FeedCache: Codable {
        let date: Date
        let channelIDs: [String]
        let videos: [VideoSummary]
    }

    init() {
        if let data = try? Data(contentsOf: file),
           let decoded = try? JSONDecoder().decode([FollowedChannel].self, from: data) {
            channels = decoded
        }
        if let data = try? Data(contentsOf: feedFile),
           let cache = try? JSONDecoder().decode(FeedCache.self, from: data),
           Set(cache.channelIDs) == Set(channels.map(\.id)) {
            feed = cache.videos
            feedDate = cache.date
        }
        if let data = try? Data(contentsOf: groupsFile),
           let decoded = try? JSONDecoder().decode([ChannelGroup].self, from: data) {
            groups = decoded
        }
        if let data = try? Data(contentsOf: knownFile),
           let decoded = try? JSONDecoder().decode([String: Set<String>].self, from: data) {
            known = decoded
        }
        updateFresh(pruning: false)
    }

    // MARK: Nouvelles vidéos

    /// Recalcule les vidéos nouvelles d'après le fil. Avec `pruning`, oublie les vidéos sorties du fil
    /// d'une chaîne qui vient de répondre : la liste ne grossit pas sans fin.
    private func updateFresh(pruning: Bool) {
        let byChannel = Dictionary(grouping: feed.filter { $0.channelID != nil }, by: { $0.channelID! })
        var result: [String: [String]] = [:]
        var changed = false
        for (channel, videos) in byChannel {
            let ids = videos.map(\.id)
            guard let seen = known[channel] else {
                known[channel] = Set(ids)
                changed = true
                continue
            }
            let new = ids.filter { !seen.contains($0) }
            if !new.isEmpty { result[channel] = new }
            if pruning {
                let kept = seen.intersection(ids)
                if kept.count != seen.count { known[channel] = kept; changed = true }
            }
        }
        if fresh != result { fresh = result }
        if changed { saveKnown() }
    }

    private func saveKnown() {
        guard !isTestRun, let data = try? JSONEncoder().encode(known) else { return }
        try? data.write(to: knownFile, options: .atomic)
    }

    /// La chaîne a été ouverte : ses vidéos du fil ne sont plus nouvelles.
    func markSeen(channel channelID: String) {
        guard fresh[channelID] != nil else { return }
        known[channelID, default: []].formUnion(feed.filter { $0.channelID == channelID }.map(\.id))
        fresh[channelID] = nil
        saveKnown()
    }

    func markAllSeen() {
        guard !fresh.isEmpty else { return }
        for video in feed { if let channel = video.channelID { known[channel, default: []].insert(video.id) } }
        fresh = [:]
        saveKnown()
    }

    // MARK: Catégories

    private func saveGroups() {
        guard !isTestRun, let data = try? JSONEncoder().encode(groups) else { return }
        try? data.write(to: groupsFile, options: .atomic)
    }

    func group(of channelID: String) -> ChannelGroup? {
        groups.first { $0.channelIDs.contains(channelID) }
    }

    /// Chaînes d'une catégorie, dans l'ordre alphabétique habituel.
    func channels(in group: ChannelGroup) -> [FollowedChannel] {
        channels.filter { group.channelIDs.contains($0.id) }
    }

    var ungrouped: [FollowedChannel] {
        let placed = Set(groups.flatMap(\.channelIDs))
        return channels.filter { !placed.contains($0.id) }
    }

    @discardableResult
    func addGroup(named name: String) -> UUID? {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !clean.isEmpty else { return nil }
        if let same = groups.first(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) { return same.id }
        let group = ChannelGroup(name: clean, channelIDs: [])
        groups.append(group)
        saveGroups()
        return group.id
    }

    func renameGroup(_ id: UUID, to name: String) {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !clean.isEmpty, let index = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[index].name = clean
        saveGroups()
    }

    func deleteGroup(_ id: UUID) {
        groups.removeAll { $0.id == id }
        saveGroups()
    }

    func moveGroup(_ id: UUID, by step: Int) {
        guard let index = groups.firstIndex(where: { $0.id == id }) else { return }
        let target = index + step
        guard groups.indices.contains(target) else { return }
        groups.swapAt(index, target)
        saveGroups()
    }

    /// Range une chaîne dans une catégorie ; `nil` la remet hors catégorie.
    func move(channel channelID: String, to groupID: UUID?) {
        for index in groups.indices { groups[index].channelIDs.removeAll { $0 == channelID } }
        if let groupID, let index = groups.firstIndex(where: { $0.id == groupID }) { groups[index].channelIDs.append(channelID) }
        saveGroups()
    }

    /// Remplace tout le rangement (rangement automatique, ou son annulation).
    func setGroups(_ new: [ChannelGroup]) {
        let followed = Set(channels.map(\.id))
        var seen = Set<String>()
        groups = new.map { group in
            var group = group
            group.channelIDs = group.channelIDs.filter { followed.contains($0) && seen.insert($0).inserted }
            return group
        }
        saveGroups()
    }

    private func save() {
        guard !isTestRun, let data = try? JSONEncoder().encode(channels) else { return }
        try? data.write(to: file, options: .atomic)
    }

    func isFollowing(_ id: String?) -> Bool {
        guard let id else { return false }
        return channels.contains { $0.id == id }
    }

    func toggle(id: String, name: String) {
        if isFollowing(id) {
            channels.removeAll { $0.id == id }
            feed.removeAll { $0.channelID == id }
            known[id] = nil
            fresh[id] = nil
            saveKnown()
            if group(of: id) != nil { move(channel: id, to: nil) }
        } else {
            channels.append(FollowedChannel(id: id, name: name))
            channels.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        save()
        Task { await refresh(force: true) }
    }

    /// Recharge les dernières vidéos de chaque chaîne suivie, deux chaînes de front : une rafale
    /// fait passer Lumio pour un robot aux yeux de YouTube.
    /// Sans `force`, ne fait rien si le fil a moins d'une heure.
    func refresh(force: Bool) async {
        guard !loading else {
            // Le chargement en cours a été lancé avec l'ancienne liste de chaînes : il faudra le refaire.
            if force { refreshAgain = true }
            return
        }
        guard !channels.isEmpty else {
            feed = []
            return
        }
        if !force, let feedDate, Date().timeIntervalSince(feedDate) < 3600, !feed.isEmpty { return }
        loading = true
        error = nil
        refreshAgain = false
        defer {
            loading = false
            if refreshAgain { Task { await refresh(force: true) } }
        }

        let followed = channels
        var collected: [VideoSummary] = []
        var firstError: String?
        for start in stride(from: 0, to: followed.count, by: 2) {
            await withTaskGroup(of: ([VideoSummary], String?).self) { group in
                for channel in followed[start..<min(start + 2, followed.count)] {
                    group.addTask {
                        do { return (try await Engine.channelVideos(channel, limit: 8), nil) }
                        catch { return ([], error.localizedDescription) }
                    }
                }
                for await (videos, failure) in group {
                    collected += videos
                    if let failure, firstError == nil { firstError = failure }
                }
            }
        }
        // Une chaîne retirée pendant le chargement ne doit pas réapparaître dans le fil.
        let current = Set(channels.map(\.id))
        var seen = Set<String>()
        feed = collected
            .filter { current.contains($0.channelID ?? "") && seen.insert($0.id).inserted }
            .sorted { ($0.publishedAt ?? 0) > ($1.publishedAt ?? 0) }
        feedDate = Date()
        updateFresh(pruning: true)
        if feed.isEmpty { error = firstError }
        if !isTestRun, !feed.isEmpty,
           let data = try? JSONEncoder().encode(FeedCache(date: Date(), channelIDs: channels.map(\.id), videos: feed)) {
            try? data.write(to: feedFile, options: .atomic)
        }
    }
}
