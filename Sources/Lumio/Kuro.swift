import Foundation
import CryptoKit

// Onglet « Animés » : Lumio parle à un serveur Kuro (https://github.com/dgadacha/kuro) par son API REST.
// Kuro tourne à part, sur ce Mac ou ailleurs : c'est lui qui interroge AniList pour le catalogue et ses
// extensions pour trouver les épisodes. Lumio n'embarque aucun de ses fichiers et ne lui écrit rien,
// sauf les recherches et lectures demandées : la progression reste dans Lumio.

// MARK: - Modèles

/// Une œuvre du catalogue AniList, telle que Kuro la renvoie.
struct Anime: Codable, Identifiable, Hashable {
    let id: Int
    var title: Title?
    var coverImage: Cover?
    var bannerImage: String?
    var description: String?
    var episodes: Int?
    var genres: [String]?
    var meanScore: Int?
    var seasonYear: Int?
    var format: String?
    var status: String?
    var duration: Int?
    var isAdult: Bool?
    var startDate: DateParts?
    var nextAiringEpisode: NextAiring?

    struct Title: Codable, Hashable {
        var userPreferred: String?
        var romaji: String?
        var english: String?
        var native: String?
    }

    struct Cover: Codable, Hashable {
        var extraLarge: String?
        var large: String?
        var medium: String?
        var color: String?
    }

    struct DateParts: Codable, Hashable {
        var year: Int?
    }

    struct NextAiring: Codable, Hashable {
        var episode: Int?
        var airingAt: Int?
    }

    var name: String {
        title?.userPreferred ?? title?.romaji ?? title?.english ?? "Animé \(id)"
    }

    var year: Int? { seasonYear ?? startDate?.year }

    var posterURLs: [URL] {
        [coverImage?.extraLarge, coverImage?.large, coverImage?.medium].compactMap { $0 }.compactMap(URL.init(string:))
    }

    var bannerURLs: [URL] {
        ([bannerImage] + [coverImage?.extraLarge, coverImage?.large]).compactMap { $0 }.compactMap(URL.init(string:))
    }

    /// Épisodes sortis : tous pour une œuvre terminée, sinon jusqu'au prochain à paraître.
    var releasedEpisodes: Int? {
        if let next = nextAiringEpisode?.episode { return max(next - 1, 0) }
        return episodes
    }

    var formatLabel: String? {
        switch format {
        case "TV": return "Série"
        case "TV_SHORT": return "Série courte"
        case "MOVIE": return "Film"
        case "SPECIAL": return "Spécial"
        case "OVA": return "OVA"
        case "ONA": return "ONA"
        case "MUSIC": return "Clip"
        default: return nil
        }
    }

    var statusLabel: String? {
        switch status {
        case "FINISHED": return "Terminé"
        case "RELEASING": return "En cours"
        case "NOT_YET_RELEASED": return "À paraître"
        case "CANCELLED": return "Annulé"
        case "HIATUS": return "En pause"
        default: return nil
        }
    }

    /// Description d'AniList, débarrassée de son HTML (<br>, <i>…).
    var plainDescription: String {
        guard var text = description, !text.isEmpty else { return "" }
        text = text.replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var subtitleLine: String {
        var parts: [String] = []
        if let year { parts.append(String(year)) }
        if let label = formatLabel { parts.append(label) }
        if let count = releasedEpisodes ?? episodes, count > 0, format != "MOVIE" {
            parts.append("\(count) épisode\(count > 1 ? "s" : "")")
        }
        return parts.joined(separator: " · ")
    }
}

/// Un épisode proposé par une extension de Kuro.
struct AnimeEpisode: Codable, Identifiable, Hashable {
    let number: Int
    var title: String?
    var image: String?
    var description: String?
    var isFiller: Bool?
    var id: Int { number }

    var label: String {
        let base = "Épisode \(number)"
        guard let title, !title.isEmpty, title != base, title.lowercased() != "episode \(number)" else { return base }
        return "\(base) · \(title)"
    }
}

/// Une source vidéo d'un épisode : un serveur d'hébergement et l'adresse du flux.
struct AnimeVideoSource: Codable, Hashable {
    var server: String?
    var headers: [String: String]?
    let url: String
    var label: String?
    var quality: String?
    var type: String?
    var subtitles: [Subtitle]?

    struct Subtitle: Codable, Hashable {
        let url: String
        var language: String?
    }

    /// Hauteur d'image annoncée (« 1080p » → 1080), pour classer les sources.
    var height: Int {
        Int((quality ?? "").filter(\.isNumber)) ?? 0
    }
}

struct AnimeEpisodeSource: Codable, Hashable {
    let number: Int
    var videoSources: [AnimeVideoSource]?
}

/// Extension de Kuro qui trouve les épisodes (Anime-Sama, French Anime…).
struct AnimeProvider: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var lang: String?
    var episodeServers: [String]?
    var supportsDub: Bool?
}

// MARK: - Réglages

enum KuroSettings {
    static let serverKey = "kuroServer"
    static let providerKey = "kuroProvider"
    static let dubbedKey = "kuroDubbed"
    static let serverChoiceKey = "kuroServerChoice"
    /// 43211 : le port que les extensions de Kuro attendent.
    static let defaultServer = "http://127.0.0.1:43211"

    static var serverURL: URL? {
        var raw = (UserDefaults.standard.string(forKey: serverKey) ?? defaultServer).trimmingCharacters(in: .whitespaces)
        if raw.isEmpty { raw = defaultServer }
        if !raw.contains("://") { raw = "http://" + raw }
        while raw.hasSuffix("/") { raw.removeLast() }
        return URL(string: raw)
    }
}

/// Mot de passe du serveur Kuro, s'il en a un ; gardé dans le Trousseau.
enum KuroPasswordStore {
    private static let service = "local.lumio.app"
    private static let account = "kuro-server-password"
    private static let flag = "kuroPasswordSaved"

    static var hasPassword: Bool {
        ProcessInfo.processInfo.environment["LUMIO_DEBUG"] == nil && UserDefaults.standard.bool(forKey: flag)
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func save(_ password: String) -> Bool {
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(password.utf8)
        let saved = SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        UserDefaults.standard.set(saved, forKey: flag)
        cachedHash = nil
        return saved
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.set(false, forKey: flag)
        cachedHash = nil
    }

    private static var cachedHash: String?

    /// Kuro compare l'empreinte SHA-256 du mot de passe, envoyée dans l'en-tête `X-Seanime-Token`.
    static var tokenHash: String? {
        guard hasPassword else { return nil }
        if let cachedHash { return cachedHash }
        var item = query
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let password = String(data: data, encoding: .utf8), !password.isEmpty else { return nil }
        let hash = SHA256.hash(data: Data(password.utf8)).map { String(format: "%02x", $0) }.joined()
        cachedHash = hash
        return hash
    }
}

// MARK: - Client

enum KuroError: LocalizedError {
    case noServer
    case unreachable(String)
    case server(String)
    case unauthorized

    var errorDescription: String? {
        switch self {
        case .noServer: return "L'adresse du serveur Kuro n'est pas valide. Corrigez-la dans les Réglages."
        case .unreachable(let address): return "Le serveur Kuro ne répond pas à \(address). Vérifiez qu'il tourne, puis réessayez."
        case .unauthorized: return "Le serveur Kuro demande un mot de passe. Renseignez-le dans les Réglages."
        case .server(let message): return KuroError.translate(message)
        }
    }

    /// Les messages de Kuro sont en anglais ; les plus courants sont reformulés.
    private static func translate(_ message: String) -> String {
        let lower = message.lowercased()
        if lower.contains("no cached data") || lower.contains("anilist") {
            return "Kuro n'arrive pas à joindre AniList, d'où vient le catalogue (« \(message) »). AniList est peut-être en panne, ou le jeton AniList de Kuro a expiré : reconnectez-vous dans Kuro."
        }
        if lower.contains("no video source") || lower.contains("not found") || lower.contains("no episodes") {
            return "Cette extension n'a pas trouvé cet épisode (« \(message) »). Essayez l'autre version (VOSTFR ou VF) ou une autre extension."
        }
        return "Kuro a répondu : \(message)"
    }
}

/// Appels à l'API REST de Kuro. Chaque réponse est enveloppée : `{ "data": … }` ou `{ "error": "…" }`.
enum KuroClient {
    private struct Envelope<T: Decodable>: Decodable {
        let data: T?
        let error: String?
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    static func request<T: Decodable>(_ path: String, method: String = "GET", body: [String: Any]? = nil,
                                      as type: T.Type = T.self) async throws -> T {
        guard let base = KuroSettings.serverURL, let url = URL(string: base.absoluteString + "/api/v1" + path) else {
            throw KuroError.noServer
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = KuroPasswordStore.tokenHash { request.setValue(token, forHTTPHeaderField: "X-Seanime-Token") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw KuroError.unreachable(base.host.map { "\($0)\(base.port.map { ":\($0)" } ?? "")" } ?? base.absoluteString)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw KuroError.unauthorized }
        let envelope: Envelope<T>
        do {
            envelope = try JSONDecoder().decode(Envelope<T>.self, from: data)
        } catch {
            let text = String(data: data.prefix(200), encoding: .utf8) ?? ""
            throw KuroError.server(text.isEmpty ? "réponse illisible (code \(status))" : text)
        }
        if let message = envelope.error, !message.isEmpty { throw KuroError.server(message) }
        guard let value = envelope.data else { throw KuroError.server("réponse vide (code \(status))") }
        return value
    }

    // MARK: Catalogue

    private struct ListAnime: Decodable {
        let Page: Page?
        struct Page: Decodable { let media: [Anime]? }
    }

    /// Une page du catalogue AniList : tri (`TRENDING_DESC`, `SCORE_DESC`…), recherche, saison.
    static func list(sort: [String], search: String? = nil, season: String? = nil, year: Int? = nil,
                     status: [String]? = nil, perPage: Int = 24) async throws -> [Anime] {
        var body: [String: Any] = ["page": 1, "perPage": perPage, "sort": sort, "isAdult": false]
        if let search, !search.isEmpty { body["search"] = search }
        if let season { body["season"] = season }
        if let year { body["seasonYear"] = year }
        if let status { body["status"] = status }
        let result: ListAnime = try await request("/anilist/list-anime", method: "POST", body: body)
        return (result.Page?.media ?? []).filter { $0.isAdult != true }
    }

    static func providers() async throws -> [AnimeProvider] {
        try await request("/extensions/list/onlinestream-provider")
    }

    // MARK: Épisodes

    private struct EpisodeList: Decodable {
        let episodes: [AnimeEpisode]?
        let media: Anime?
    }

    static func episodes(mediaID: Int, provider: String, dubbed: Bool) async throws -> (episodes: [AnimeEpisode], media: Anime?) {
        let result: EpisodeList = try await request("/onlinestream/episode-list", method: "POST",
                                                     body: ["mediaId": mediaID, "provider": provider, "dubbed": dubbed])
        return ((result.episodes ?? []).sorted { $0.number < $1.number }, result.media)
    }

    static func source(mediaID: Int, episode: Int, provider: String, dubbed: Bool) async throws -> AnimeEpisodeSource {
        try await request("/onlinestream/episode-source", method: "POST",
                          body: ["mediaId": mediaID, "episodeNumber": episode, "provider": provider, "dubbed": dubbed])
    }

    /// Adresse que le lecteur ouvre. Un hébergeur qui exige des en-têtes (Referer…) passe par le relais
    /// de Kuro, qui les ajoute et réécrit les listes HLS pour que chaque segment passe aussi par lui.
    static func playableURL(for source: AnimeVideoSource) -> URL? {
        let headers = source.headers ?? [:]
        // Une adresse en http:// simple serait refusée par macOS (App Transport Security) : le relais la sert.
        let insecure = source.url.lowercased().hasPrefix("http://")
        guard !headers.isEmpty || insecure else { return URL(string: source.url) }
        guard let base = KuroSettings.serverURL,
              var components = URLComponents(string: base.absoluteString + "/api/v1/proxy"),
              let json = try? JSONSerialization.data(withJSONObject: headers),
              let headerText = String(data: json, encoding: .utf8) else { return URL(string: source.url) }
        components.queryItems = [URLQueryItem(name: "url", value: source.url)]
            + (headers.isEmpty ? [] : [URLQueryItem(name: "headers", value: headerText)])
        // `+` et `&` doivent rester encodés dans la valeur, ce que URLComponents ne fait pas seul.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }

    /// En-têtes que le lecteur ajoute à ses requêtes : le mot de passe de Kuro, quand il y en a un.
    static var playerHeaders: [String: String] {
        KuroPasswordStore.tokenHash.map { ["X-Seanime-Token": $0] } ?? [:]
    }
}
