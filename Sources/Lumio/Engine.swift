import Foundation

enum EngineError: LocalizedError {
    case missing
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .missing:
            return L("Moteur de téléchargement introuvable. Installez-le depuis Réglages.")
        case .failed(let message):
            return message
        }
    }
}

struct EngineInfo: Equatable {
    var path: String?
    var version: String?
    var managed = false

    /// Vrai si la version a plus de 60 jours : YouTube change souvent, un moteur ancien échoue.
    var outdated: Bool {
        guard let version else { return false }
        let parts = version.split(separator: ".").prefix(3).compactMap { Int($0) }
        guard parts.count == 3,
              let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return false }
        return Date().timeIntervalSince(date) > 60 * 86_400
    }
}

/// Enveloppe autour de yt-dlp : recherche, métadonnées, mise à jour du moteur.
enum Engine {
    static let managedBinary = Paths.engineDir.appendingPathComponent("bin/yt-dlp")

    static func binary() -> URL? {
        let candidates = [
            managedBinary.path,
            "/opt/homebrew/bin/yt-dlp",
            "/usr/local/bin/yt-dlp",
        ]
        return candidates.first(where: FileManager.default.isExecutableFile(atPath:)).map(URL.init(fileURLWithPath:))
    }

    /// Une app lancée depuis le Finder n'hérite pas du PATH du shell :
    /// on le fournit pour que yt-dlp trouve ffmpeg et le moteur JavaScript.
    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        env["PATH"] = [
            "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.deno/bin", "\(home)/.local/bin",
            "/usr/bin", "/bin", "/usr/sbin", "/sbin",
        ].joined(separator: ":")
        env["PYTHONUNBUFFERED"] = "1"
        env["LC_ALL"] = "en_US.UTF-8"
        return env
    }

    static func run(
        _ arguments: [String],
        onLine: (@Sendable (String) -> Void)? = nil,
        register: (@Sendable (Process) -> Void)? = nil
    ) async throws -> ProcResult {
        guard let binary = binary() else { throw EngineError.missing }
        return try await ProcessRunner.run(binary, arguments, env: environment, onLine: onLine, register: register)
    }

    static func info() async -> EngineInfo {
        guard let binary = binary() else { return EngineInfo() }
        let result = try? await ProcessRunner.run(binary, ["--version"], env: environment)
        let version = result.map { String(decoding: $0.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
        return EngineInfo(path: binary.path, version: version?.isEmpty == false ? version : nil, managed: binary == managedBinary)
    }

    static func lastError(_ stderr: String) -> String {
        let lines = stderr.split(separator: "\n").map(String.init)
        let error = lines.last { $0.hasPrefix("ERROR:") } ?? lines.last ?? L("Erreur inconnue")
        if isBotCheck(error) {
            return L("YouTube demande une vérification anti-robot et refuse cette vidéo pour l'instant. Réessayez dans quelques minutes.")
        }
        return error.replacingOccurrences(of: "ERROR: ", with: "")
    }

    /// YouTube refuse en demandant de prouver qu'on n'est pas un robot : cela arrive par périodes,
    /// quand trop de demandes sont parties de la même connexion.
    static func isBotCheck(_ stderr: String) -> Bool {
        stderr.contains("not a bot") || stderr.contains("HTTP Error 429")
    }

    /// Autres façons de demander une vidéo à YouTube, essayées dans l'ordre quand la voie habituelle
    /// est refusée pour vérification anti-robot. La première garde toutes les définitions ; la
    /// seconde, plus pauvre, permet au moins de lire.
    private static let fallbackClients = ["web_embedded", "android_vr"]
    /// Tant que YouTube refuse la voie habituelle, on commence par celle qui a marché : insister
    /// prolonge le refus.
    private static let detour = Detour()

    private actor Detour {
        private var client: String?
        private var until = Date.distantPast
        func current() -> String? { Date() < until ? client : nil }
        func remember(_ client: String) { self.client = client; until = Date().addingTimeInterval(30 * 60) }
        func clear() { client = nil }
    }

    /// Demande à YouTube une réponse JSON (fiche d'une vidéo, liste, commentaires), avec un second
    /// essai par une autre voie s'il réclame une vérification anti-robot. `base` porte les options
    /// et l'adresse, sans `-J`.
    static func json(_ base: [String], register: (@Sendable (Process) -> Void)? = nil) async throws -> [String: Any] {
        func attempt(_ client: String?) async throws -> ([String: Any]?, String) {
            // Sous le pilote de test, LUMIO_FORCE_BOTCHECK simule le refus de la voie habituelle.
            let environment = ProcessInfo.processInfo.environment
            if client == nil, environment["LUMIO_DEBUG"] != nil, environment["LUMIO_FORCE_BOTCHECK"] != nil {
                return (nil, "ERROR: Sign in to confirm you’re not a bot")
            }
            var arguments = ["-J", "--no-warnings"] + base
            if let client {
                // Une seule option « youtube: » compte : on complète celle de l'appelant s'il en a une.
                if let index = arguments.firstIndex(where: { $0.hasPrefix("youtube:") }) {
                    arguments[index] += ";player_client=\(client)"
                } else {
                    arguments.insert(contentsOf: ["--extractor-args", "youtube:player_client=\(client)"], at: 2)
                }
            }
            let result = try await run(arguments, register: register)
            return (try? JSONSerialization.jsonObject(with: result.out) as? [String: Any], result.err)
        }
        let preferred = await detour.current()
        var (root, stderr) = try await attempt(preferred)
        if let root { return root }
        if preferred != nil {
            // Le détour ne marche plus : on revient à la voie habituelle.
            await detour.clear()
            (root, stderr) = try await attempt(nil)
            if let root { return root }
        }
        guard isBotCheck(stderr) else { throw EngineError.failed(lastError(stderr)) }
        for client in fallbackClients where client != preferred {
            try Task.checkCancellation()
            let (other, _) = try await attempt(client)
            if let other {
                await detour.remember(client)
                return other
            }
        }
        throw EngineError.failed(lastError(stderr))
    }

    // MARK: Recherche

    /// Recherche par mots-clés, ou liste le contenu d'une URL (vidéo, playlist, chaîne).
    static func search(_ query: String, limit: Int) async throws -> [VideoSummary] {
        try await list(query, limit: limit).videos
    }

    /// Comme `search`, avec en plus les visuels de la chaîne quand la liste est celle d'une chaîne.
    static func list(_ query: String, limit: Int) async throws -> (videos: [VideoSummary], art: ChannelArt?) {
        let isURL = query.hasPrefix("http://") || query.hasPrefix("https://")
        let target = isURL ? query : "ytsearch\(limit):\(query)"
        let root = try await json(["--flat-playlist", "--playlist-end", "\(limit)", target])
        let entries = (root["entries"] as? [[String: Any]]) ?? [root]
        // La liste d'une chaîne ne répète pas son nom sur chaque vidéo : on le reprend de l'en-tête.
        let listChannel = root["channel"] as? String
        let listChannelID = root["channel_id"] as? String
        var seen = Set<String>()
        let videos = entries.compactMap(summary(from:)).filter { seen.insert($0.id).inserted }.map { video -> VideoSummary in
            var video = video
            if video.channel == nil { video.channel = listChannel }
            if video.channelID == nil { video.channelID = listChannelID }
            return video
        }
        return (await OriginalTitles.shared.restore(videos), listChannelID == nil ? nil : channelArt(from: root))
    }

    /// Avatar (image carrée) et bannière (image très large) parmi les vignettes d'une chaîne.
    private static func channelArt(from root: [String: Any]) -> ChannelArt? {
        let thumbs = (root["thumbnails"] as? [[String: Any]]) ?? []
        func url(_ thumb: [String: Any]?) -> String? { thumb?["url"] as? String }
        let sized = thumbs.filter { number($0["width"]) != nil && number($0["height"]) != nil }
        let square = sized.filter { number($0["width"]) == number($0["height"]) }
            .max { (number($0["width"]) ?? 0) < (number($1["width"]) ?? 0) }
        // La plus large qui reste raisonnable à charger.
        let wide = sized.filter { (number($0["width"]) ?? 0) > (number($0["height"]) ?? 0) * 3 }
        let banner = wide.filter { (number($0["width"]) ?? 0) <= 2200 }.max { (number($0["width"]) ?? 0) < (number($1["width"]) ?? 0) }
            ?? wide.min { (number($0["width"]) ?? 0) < (number($1["width"]) ?? 0) }
        let art = ChannelArt(
            avatar: url(square) ?? url(thumbs.first { $0["id"] as? String == "avatar_uncropped" }),
            banner: url(banner),
            followers: number(root["channel_follower_count"]).map(Int.init)
        )
        return art.avatar == nil && art.banner == nil ? nil : art
    }

    /// Dernières vidéos d'une chaîne suivie, avec leur date approximative pour pouvoir trier le fil.
    static func channelVideos(_ channel: FollowedChannel, limit: Int) async throws -> [VideoSummary] {
        let result = try await run([
            "--flat-playlist", "-J", "--playlist-end", "\(limit)", "--no-warnings",
            "--extractor-args", "youtubetab:approximate_date", channel.videosURL,
        ])
        guard let root = try? JSONSerialization.jsonObject(with: result.out) as? [String: Any] else {
            throw EngineError.failed(lastError(result.err))
        }
        let videos = ((root["entries"] as? [[String: Any]]) ?? []).compactMap(summary(from:)).map { video -> VideoSummary in
            var video = video
            video.channel = channel.name
            video.channelID = channel.id
            return video
        }
        return await OriginalTitles.shared.restore(videos)
    }

    private static func summary(from entry: [String: Any]) -> VideoSummary? {
        guard let id = entry["id"] as? String, id.count == 11,
              let title = entry["title"] as? String else { return nil }
        if let url = entry["url"] as? String, url.contains("/shorts/") { return nil }
        guard let duration = number(entry["duration"]), duration > 0 else { return nil }
        let thumbs = (entry["thumbnails"] as? [[String: Any]]) ?? []
        let best = thumbs.max { (number($0["width"]) ?? 0) < (number($1["width"]) ?? 0) }
        return VideoSummary(
            id: id,
            title: title,
            channel: (entry["channel"] as? String) ?? (entry["uploader"] as? String),
            duration: duration,
            viewCount: number(entry["view_count"]).map(Int.init),
            thumbnail: (best?["url"] as? String) ?? (entry["thumbnail"] as? String),
            channelID: entry["channel_id"] as? String,
            publishedAt: number(entry["timestamp"])
        )
    }

    // MARK: Détail

    static func detail(for video: VideoSummary, register: (@Sendable (Process) -> Void)? = nil) async throws -> VideoDetail {
        let root = try await json(["--no-playlist", video.url], register: register)
        let formats: [YTFormat] = ((root["formats"] as? [[String: Any]]) ?? []).compactMap { f in
            guard let id = f["format_id"] as? String else { return nil }
            return YTFormat(
                id: id,
                ext: (f["ext"] as? String) ?? "",
                vcodec: (f["vcodec"] as? String) ?? "none",
                acodec: (f["acodec"] as? String) ?? "none",
                height: number(f["height"]).map(Int.init),
                fps: number(f["fps"]),
                tbr: number(f["tbr"]),
                size: (number(f["filesize"]) ?? number(f["filesize_approx"])).map(Int64.init),
                language: f["language"] as? String,
                note: (f["format_note"] as? String) ?? "",
                proto: (f["protocol"] as? String) ?? ""
            )
        }
        var summary = video
        summary.title = (root["title"] as? String) ?? video.title
        summary.channel = (root["channel"] as? String) ?? video.channel
        summary.channelID = (root["channel_id"] as? String) ?? video.channelID
        summary.duration = number(root["duration"]) ?? video.duration
        summary.viewCount = number(root["view_count"]).map(Int.init) ?? video.viewCount
        return VideoDetail(
            summary: summary,
            description: (root["description"] as? String) ?? "",
            uploadDate: root["upload_date"] as? String,
            likeCount: number(root["like_count"]).map(Int.init),
            formats: formats,
            subtitles: tracks(root["subtitles"], auto: false),
            autoSubtitles: tracks(root["automatic_captions"], auto: true),
            chapterCount: (root["chapters"] as? [Any])?.count ?? 0,
            chapters: ((root["chapters"] as? [[String: Any]]) ?? []).compactMap { chapter in
                guard let start = number(chapter["start_time"]), let title = chapter["title"] as? String else { return nil }
                return Chapter(start: start, title: title)
            },
            storyboard: storyboard(from: (root["formats"] as? [[String: Any]]) ?? []),
            streamURL: ((root["formats"] as? [[String: Any]]) ?? [])
                .first { ($0["protocol"] as? String)?.hasPrefix("m3u8") == true && $0["manifest_url"] is String }?["manifest_url"] as? String,
            // La piste d'origine est celle que yt-dlp note le mieux ; à défaut, la langue déclarée de la vidéo.
            originalLanguage: (((root["formats"] as? [[String: Any]]) ?? [])
                .first { number($0["language_preference"]) == 10 && $0["language"] is String }?["language"] as? String)
                ?? (root["language"] as? String)
        )
    }

    /// Planches de vignettes : la définition la plus proche de la taille de l'aperçu du lecteur.
    private static func storyboard(from formats: [[String: Any]]) -> Storyboard? {
        let boards: [Storyboard] = formats.compactMap { format in
            guard (format["protocol"] as? String)?.hasPrefix("mhtml") == true,
                  let rows = number(format["rows"]).map(Int.init), let columns = number(format["columns"]).map(Int.init),
                  let width = number(format["width"]).map(Int.init), let height = number(format["height"]).map(Int.init),
                  let fps = number(format["fps"]), fps > 0, rows > 0, columns > 0 else { return nil }
            let sheets = ((format["fragments"] as? [[String: Any]]) ?? []).compactMap { fragment -> Storyboard.Sheet? in
                guard let url = fragment["url"] as? String else { return nil }
                return Storyboard.Sheet(url: url, duration: number(fragment["duration"]) ?? 0)
            }
            guard !sheets.isEmpty else { return nil }
            return Storyboard(sheets: sheets, rows: rows, columns: columns, width: width, height: height, fps: fps)
        }
        let fitting = boards.filter { $0.width <= 260 }.max { $0.width < $1.width }
        return fitting ?? boards.min { $0.width < $1.width }
    }

    private static func tracks(_ raw: Any?, auto: Bool) -> [SubTrack] {
        guard let dict = raw as? [String: Any] else { return [] }
        return dict.keys
            .filter { $0 != "live_chat" }
            .map { code -> SubTrack in
                let entries = dict[code] as? [[String: Any]]
                let name = (entries?.first?["name"] as? String) ?? Fmt.language(code)
                let vtt = entries?.first { $0["ext"] as? String == "vtt" }?["url"] as? String
                return SubTrack(code: code, name: name, auto: auto, url: vtt)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }

    // MARK: Mise à jour du moteur

    /// Installe ou met à jour une copie privée de yt-dlp dans le dossier de données de l'app
    /// (environnement Python isolé : rien n'est modifié ailleurs sur le système).
    static func installOrUpdate(log: @escaping @Sendable (String) -> Void) async throws {
        let pythons = ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
        guard let python = pythons.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw EngineError.failed(L("Python 3 est introuvable (requis pour installer le moteur)."))
        }
        let venvPython = Paths.engineDir.appendingPathComponent("bin/python3")
        if !FileManager.default.isExecutableFile(atPath: venvPython.path) {
            log(L("Création de l'environnement…"))
            let created = try await ProcessRunner.run(
                URL(fileURLWithPath: python), ["-m", "venv", Paths.engineDir.path], env: environment)
            guard created.status == 0 else { throw EngineError.failed(created.err) }
        }
        log(L("Téléchargement de la dernière version…"))
        let installed = try await ProcessRunner.run(
            venvPython,
            ["-m", "pip", "install", "--upgrade", "--disable-pip-version-check", "yt-dlp[default,curl-cffi]"],
            env: environment,
            onLine: { line in if !line.isEmpty { log(String(line.prefix(90))) } }
        )
        guard installed.status == 0 else {
            throw EngineError.failed(installed.err.split(separator: "\n").last.map(String.init) ?? L("Échec de l'installation"))
        }
    }
}

// MARK: - Sous-titres WebVTT

struct Cue {
    let start: Double
    var end: Double
    let text: String
}

enum VTT {
    static func parse(_ source: String) -> [Cue] {
        var cues: [Cue] = []
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            guard line.contains("-->") else { continue }
            let parts = line.components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = time(parts[0]),
                  let end = time(parts[1].trimmingCharacters(in: .whitespaces).components(separatedBy: " ")[0])
            else { continue }
            var body: [String] = []
            while index < lines.count, !lines[index].isEmpty, !lines[index].contains("-->") {
                body.append(lines[index])
                index += 1
            }
            // Sous-titres automatiques : chaque phrase est répétée dans des blocs de transition
            // de 10 ms. On les écarte, puis on comble le trou qu'ils laissent.
            let text = clean(body.joined(separator: "\n"))
            if !text.isEmpty, end - start >= 0.05 {
                cues.append(Cue(start: start, end: end, text: text))
            }
        }
        for i in cues.indices.dropLast() where cues[i + 1].start - cues[i].end < 0.15 && cues[i + 1].start > cues[i].start {
            cues[i].end = cues[i + 1].start
        }
        return cues
    }

    private static func time(_ raw: String) -> Double? {
        let parts = raw.trimmingCharacters(in: .whitespaces).split(separator: ":").map { Double($0.replacingOccurrences(of: ",", with: ".")) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    private static func clean(_ text: String) -> String {
        var result = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, value) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&#39;": "'", "&quot;": "\""] {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        return result
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
