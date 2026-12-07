import Foundation

// YouTube traduit les titres des listes selon la langue de la requête : une vidéo française
// dont l'auteur a fourni un titre anglais arrive en anglais. Le service d'intégration de YouTube,
// lui, donne toujours le titre d'origine : on s'en sert pour corriger les listes.

actor OriginalTitles {
    static let shared = OriginalTitles()

    private var known: [String: String]
    /// Vidéos sans réponse (privées, intégration interdite) : on ne redemande pas pendant cette session.
    private var missing = Set<String>()
    private var dirty = false
    private let file = Paths.support.appendingPathComponent("titles.json")
    private let isTestRun = ProcessInfo.processInfo.environment["LUMIO_DEBUG"] != nil
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4
        config.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: config)
    }()

    private init() {
        let data = try? Data(contentsOf: Paths.support.appendingPathComponent("titles.json"))
        known = data.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
    }

    /// Remplace les titres par ceux d'origine. Ce qui n'a pas répondu à temps garde le titre reçu.
    func restore(_ videos: [VideoSummary]) async -> [VideoSummary] {
        let wanted = videos.map(\.id).filter { known[$0] == nil && !missing.contains($0) }
        if !wanted.isEmpty {
            let session = session
            let found = await withTaskGroup(of: (String, String?).self) { group -> [(String, String?)] in
                for id in wanted { group.addTask { (id, await Self.fetch(id, session: session)) } }
                var all: [(String, String?)] = []
                for await pair in group { all.append(pair) }
                return all
            }
            for (id, title) in found {
                if let title { known[id] = title; dirty = true } else { missing.insert(id) }
            }
            save()
        }
        return videos.map { video in
            guard let title = known[video.id] else { return video }
            var video = video
            video.title = title
            return video
        }
    }

    private static func fetch(_ id: String, session: URLSession) async -> String? {
        guard let url = URL(string: "https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=\(id)"),
              let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = root["title"] as? String, !title.isEmpty else { return nil }
        return title
    }

    private func save() {
        guard dirty, !isTestRun else { return }
        dirty = false
        // Le cache reste borné : au-delà, on le vide et il se reconstruit à l'usage.
        if known.count > 20_000 { known = [:] }
        if let data = try? JSONEncoder().encode(known) { try? data.write(to: file, options: .atomic) }
    }
}
