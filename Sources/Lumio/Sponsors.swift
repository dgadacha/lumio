import Foundation
import CryptoKit

// Passages à sauter dans une vidéo YouTube (sponsor, autopromotion, rappel d'abonnement, intro,
// générique de fin), signalés par la communauté SponsorBlock (données sous licence CC BY-NC-SA 4.0,
// https://sponsor.ajay.app).

struct SkipSegment: Identifiable, Hashable {
    let id: String
    let start: Double
    let end: Double
    let category: String

    /// Ce qui vient d'être passé, tel qu'affiché à l'écran et sur la télécommande.
    /// Bouton proposé quand on regarde le passage au lieu de le sauter.
    var skipTitle: String {
        switch category {
        case "sponsor": return L("Passer le sponsor")
        case "selfpromo": return L("Passer l'autopromotion")
        case "interaction": return L("Passer le rappel d'abonnement")
        case "intro": return L("Passer l'intro")
        case "outro": return L("Passer le générique de fin")
        default: return L("Passer ce passage")
        }
    }

    var label: String {
        switch category {
        case "sponsor": return L("Sponsor passé")
        case "selfpromo": return L("Autopromotion passée")
        case "interaction": return L("Rappel d'abonnement passé")
        case "intro": return L("Intro passée")
        case "outro": return L("Générique de fin passé")
        default: return L("Passage passé")
        }
    }
}

actor Sponsors {
    static let shared = Sponsors()

    static var enabled: Bool { UserDefaults.standard.object(forKey: "skipSponsors") as? Bool ?? true }
    static var introsToo: Bool { UserDefaults.standard.object(forKey: "skipIntros") as? Bool ?? true }

    private var cache: [String: [SkipSegment]] = [:]
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        return URLSession(configuration: config)
    }()

    /// Segments d'une vidéo, dans l'ordre. Vide si rien n'est signalé ou si le service ne répond pas.
    func segments(for videoID: String) async -> [SkipSegment] {
        let all: [SkipSegment]
        if let known = cache[videoID] {
            all = known
        } else if let fetched = await fetch(videoID) {
            cache[videoID] = fetched
            all = fetched
        } else {
            all = []
        }
        let wanted: Set<String> = Self.introsToo
            ? ["sponsor", "selfpromo", "interaction", "intro", "outro"]
            : ["sponsor", "selfpromo", "interaction"]
        return all.filter { wanted.contains($0.category) }
    }

    /// Le service ne reçoit que le début de l'empreinte de l'identifiant, partagé par une centaine
    /// de vidéos : il ne peut pas savoir laquelle est regardée. Nul si la requête échoue.
    private func fetch(_ videoID: String) async -> [SkipSegment]? {
        let hash = SHA256.hash(data: Data(videoID.utf8)).map { String(format: "%02x", $0) }.joined()
        var parts = URLComponents(string: "https://sponsor.ajay.app/api/skipSegments/\(hash.prefix(4))")
        parts?.queryItems = [
            URLQueryItem(name: "categories", value: #"["sponsor","selfpromo","interaction","intro","outro"]"#),
            URLQueryItem(name: "actionTypes", value: #"["skip"]"#),
        ]
        guard let url = parts?.url, let (data, response) = try? await session.data(from: url),
              let status = (response as? HTTPURLResponse)?.statusCode else { return nil }
        // 404 : aucune vidéo de ce groupe n'a de segment.
        if status == 404 { return [] }
        guard status == 200, let videos = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        let entry = videos.first { $0["videoID"] as? String == videoID }
        let raw = (entry?["segments"] as? [[String: Any]]) ?? []
        return raw.compactMap { item -> SkipSegment? in
            guard let id = item["UUID"] as? String, let category = item["category"] as? String,
                  let range = item["segment"] as? [NSNumber], range.count == 2 else { return nil }
            let start = range[0].doubleValue, end = range[1].doubleValue
            guard start.isFinite, end.isFinite, start >= 0, end - start >= 1 else { return nil }
            return SkipSegment(id: id, start: start, end: end, category: category)
        }
        .sorted { $0.start < $1.start }
    }
}
