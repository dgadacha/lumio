import Foundation

// MARK: - Catalogue

struct VideoSummary: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var channel: String?
    var duration: Double?
    var viewCount: Int?
    var thumbnail: String?
    /// Identifiant de la chaîne, quand la source le donne. Optionnel : absent des fichiers plus anciens.
    var channelID: String? = nil
    /// Date de publication approximative (secondes depuis 1970), connue pour les fils d'abonnements.
    var publishedAt: Double? = nil

    var url: String { "https://www.youtube.com/watch?v=\(id)" }

    var cardImages: [URL] {
        [thumbnail, "https://i.ytimg.com/vi/\(id)/mqdefault.jpg"]
            .compactMap { $0 }.compactMap(URL.init(string:))
    }

    var heroImages: [URL] {
        ["https://i.ytimg.com/vi/\(id)/maxresdefault.jpg", thumbnail, "https://i.ytimg.com/vi/\(id)/hqdefault.jpg"]
            .compactMap { $0 }.compactMap(URL.init(string:))
    }

    var subtitleLine: String {
        [channel, Fmt.views(viewCount)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct HomeRow: Codable, Identifiable, Hashable {
    var id: String { title }
    let title: String
    let query: String
    var items: [VideoSummary]
    /// Pour les rangées suggérées par Claude : pourquoi elle est proposée.
    var reason: String? = nil
    /// Vrai pour la rangée « Parce que vous avez cherché… ». Absent des caches écrits avant ce champ.
    var searched: Bool? = nil

    /// Rangée tirée d'une recherche récente, quelle que soit la langue de son titre. Pour un cache
    /// plus ancien, sans le champ, on la reconnaît au début de son titre, en français ou en anglais.
    var fromSearch: Bool {
        searched ?? (title.hasPrefix("Parce que") || title.hasPrefix("Because you"))
    }
}

enum VCodec: String, Codable, CaseIterable, Hashable {
    case h264, av1, vp9

    static func from(_ raw: String) -> VCodec? {
        if raw.hasPrefix("avc") { return .h264 }
        if raw.hasPrefix("av01") { return .av1 }
        if raw.hasPrefix("vp9") || raw.hasPrefix("vp09") { return .vp9 }
        return nil
    }

    var label: String {
        switch self {
        case .h264: return "H.264"
        case .av1: return "AV1"
        case .vp9: return "VP9"
        }
    }

    var container: String { self == .vp9 ? "mkv" : "mp4" }
    var selector: String {
        switch self {
        case .h264: return "[vcodec^=avc]"
        case .av1: return "[vcodec^=av01]"
        case .vp9: return "[vcodec^=vp]"
        }
    }
}

struct YTFormat: Hashable {
    let id: String
    let ext: String
    let vcodec: String
    let acodec: String
    let height: Int?
    let fps: Double?
    let tbr: Double?
    let size: Int64?
    let language: String?
    let note: String
    let proto: String

    var isVideo: Bool { vcodec != "none" && !proto.hasPrefix("mhtml") }
    var isAudioOnly: Bool { vcodec == "none" && acodec != "none" }
    var codec: VCodec? { VCodec.from(vcodec) }
}

struct SubTrack: Codable, Hashable, Identifiable {
    let code: String
    let name: String
    let auto: Bool
    /// Adresse du fichier WebVTT chez YouTube, pour la lecture en streaming.
    var url: String? = nil
    var id: String { (auto ? "a:" : "m:") + code }
}

/// Chapitre d'une vidéo : où il commence, et son titre.
struct Chapter: Hashable {
    let start: Double
    let title: String
}

/// Planches de vignettes que YouTube fournit pour survoler la barre de progression : chaque image
/// (« planche ») est une grille de petites captures prises à intervalle régulier.
struct Storyboard: Hashable {
    struct Sheet: Hashable {
        let url: String
        let duration: Double
    }

    let sheets: [Sheet]
    let rows: Int
    let columns: Int
    let width: Int
    let height: Int
    /// Captures par seconde de vidéo.
    let fps: Double

    /// Planche et case de la capture la plus proche d'un instant.
    func tile(at seconds: Double) -> (sheet: Int, index: Int)? {
        let perSheet = rows * columns
        guard perSheet > 0, fps > 0, !sheets.isEmpty else { return nil }
        let frame = max(0, Int(seconds * fps))
        let sheet = min(frame / perSheet, sheets.count - 1)
        return (sheet, sheet == frame / perSheet ? frame % perSheet : perSheet - 1)
    }
}

/// Visuels d'une chaîne YouTube.
struct ChannelArt: Codable, Hashable {
    var avatar: String?
    var banner: String?
    var followers: Int?
}

struct VideoDetail {
    let summary: VideoSummary
    let description: String
    let uploadDate: String?
    let likeCount: Int?
    let formats: [YTFormat]
    let subtitles: [SubTrack]
    let autoSubtitles: [SubTrack]
    let chapterCount: Int
    var chapters: [Chapter] = []
    var storyboard: Storyboard? = nil
    /// Manifeste adaptatif (HLS) que le lecteur système lit sans téléchargement. Il expire après quelques heures.
    var streamURL: String? = nil
    var fetchedAt = Date()
    /// Langue dans laquelle la vidéo a été tournée (« en-US »), quand YouTube en propose des doublages.
    var originalLanguage: String? = nil

    /// Flux vidéo directs (HTTP), ceux que yt-dlp privilégie.
    var videoFormats: [YTFormat] {
        formats.filter { $0.isVideo && $0.proto.hasPrefix("http") && $0.codec != nil && ($0.height ?? 0) >= 144 }
    }

    var audioFormats: [YTFormat] {
        formats.filter { $0.isAudioOnly && $0.proto.hasPrefix("http") }
    }

    var heights: [Int] {
        Array(Set(videoFormats.compactMap(\.height))).sorted(by: >)
    }

    func codecs(at height: Int) -> Set<VCodec> {
        Set(videoFormats.filter { $0.height == height }.compactMap(\.codec))
    }

    func heightLabel(_ height: Int) -> String {
        let fps = videoFormats.filter { $0.height == height }.compactMap(\.fps).max() ?? 0
        return "\(height)p" + (fps > 30 ? "\(Int(fps.rounded()))" : "")
    }

    static func heightTag(_ height: Int) -> String? {
        switch height {
        case 4320...: return "8K"
        case 2160..<4320: return "4K"
        case 1440..<2160: return "QHD"
        case 1080..<1440: return "HD"
        default: return nil
        }
    }

    /// Langues audio distinctes (pistes doublées).
    var audioLanguages: [String] {
        var seen = Set<String>(), ordered: [String] = []
        for format in audioFormats {
            guard let language = format.language, !language.isEmpty, seen.insert(language).inserted else { continue }
            ordered.append(language)
        }
        return ordered.count > 1 ? ordered : []
    }

    func estimatedSize(_ options: DownloadOptions) -> Int64? {
        let audios = audioFormats.filter { options.audioLanguage == nil || $0.language == options.audioLanguage }
        let wantsOpus = options.kind == .video ? options.codec == .vp9 : options.audioFormat == .opus
        let preferred = audios.filter { wantsOpus ? $0.acodec == "opus" : $0.acodec.hasPrefix("mp4a") }
        let audio = (preferred.isEmpty ? audios : preferred).max { ($0.tbr ?? 0) < ($1.tbr ?? 0) }
        guard options.kind == .video else { return audio?.size }
        let video = videoFormats
            .filter { $0.height == options.height && $0.codec == options.codec }
            .max { ($0.tbr ?? 0) < ($1.tbr ?? 0) }
        guard let videoSize = video?.size else { return nil }
        return videoSize + (audio?.size ?? 0)
    }

    /// Taille estimée, ramenée à la part de la vidéo que couvre le passage choisi.
    func estimatedDownload(_ options: DownloadOptions) -> Int64? {
        guard let full = estimatedSize(options) else { return nil }
        guard let clip = options.clip, let duration = summary.duration, duration > 0 else { return full }
        return Int64(Double(full) * min(1, (clip.upperBound - clip.lowerBound) / duration))
    }
}

// MARK: - Options de téléchargement

enum MediaKind: String, Codable { case video, audio }

enum AudioFormat: String, Codable, CaseIterable {
    case m4a, mp3, opus, flac

    var label: String {
        switch self {
        case .m4a: return "M4A"
        case .mp3: return "MP3"
        case .opus: return "Opus"
        case .flac: return "FLAC"
        }
    }

    var detail: String {
        switch self {
        case .m4a: return L("AAC, sans réencodage")
        case .mp3: return L("universel")
        case .opus: return L("le plus léger")
        case .flac: return L("sans perte")
        }
    }
}

struct DownloadOptions: Hashable {
    var kind: MediaKind = .video
    var height: Int = 1080
    var codec: VCodec = .h264
    var audioFormat: AudioFormat = .m4a
    var audioLanguage: String? = nil
    var subtitles: Set<SubTrack> = []
    var embedSubtitles = true
    var embedMetadata = true
    var embedChapters = true
    var removeSponsors = false
    /// Passage à télécharger, en secondes depuis le début ; nil pour la vidéo entière.
    var clip: ClosedRange<Double>? = nil

    var qualityLabel: String {
        kind == .audio ? "Audio \(audioFormat.label)" : "\(height)p \(codec.label)"
    }

    /// « 1:20 – 2:45 » pour un passage, nil pour la vidéo entière.
    var clipLabel: String? {
        clip.map { "\(Fmt.clock($0.lowerBound)) – \(Fmt.clock($0.upperBound))" }
    }

    /// Arguments yt-dlp correspondant à ces choix.
    func arguments() -> [String] {
        var args: [String] = []
        let language = audioLanguage.map { "[language^=\($0)]" } ?? ""
        switch kind {
        case .video:
            let h = "[height<=\(height)]"
            let audioCodec = codec == .vp9 ? "[acodec=opus]" : "[acodec^=mp4a]"
            let selector = [
                "bv*\(h)\(codec.selector)+ba\(audioCodec)\(language)",
                "bv*\(h)\(codec.selector)+ba\(language)",
                "bv*\(h)\(codec.selector)+ba",
                "bv*\(h)+ba",
                "b\(h)",
                "b",
            ].joined(separator: "/")
            args += ["-f", selector, "--merge-output-format", codec.container]
        case .audio:
            let prefer = audioFormat == .m4a ? "ba[ext=m4a]\(language)/" : ""
            args += ["-f", "\(prefer)ba\(language)/ba/b", "-x", "--audio-format", audioFormat.rawValue, "--audio-quality", "0"]
        }
        if let clip {
            // Coupe exacte à la seconde demandée : sans images clés forcées, le passage commencerait
            // à l'image clé précédente, parfois plusieurs secondes trop tôt.
            args += ["--download-sections", "*\(Self.stamp(clip.lowerBound))-\(Self.stamp(clip.upperBound))", "--force-keyframes-at-cuts"]
        }
        // Sous-titres, chapitres et retrait des sponsors portent sur la vidéo entière : leurs temps
        // ne correspondraient plus à un passage.
        if clip == nil, !subtitles.isEmpty {
            let embed = embedSubtitles && kind == .video
            // --write-subs est aussi requis à l'intégration : sans lui, yt-dlp efface les .vtt
            // une fois intégrés, alors que le lecteur de l'app lit ces fichiers.
            if embed || subtitles.contains(where: { !$0.auto }) { args.append("--write-subs") }
            if subtitles.contains(where: { $0.auto }) { args.append("--write-auto-subs") }
            let codes = Array(Set(subtitles.map(\.code))).sorted().joined(separator: ",")
            args += ["--sub-langs", codes, "--sub-format", "vtt/best", "--convert-subs", "vtt", "--sleep-subtitles", "1"]
            if embed { args.append("--embed-subs") }
        }
        if embedMetadata { args += ["--embed-metadata", "--embed-thumbnail"] }
        if clip == nil {
            if embedChapters { args.append("--embed-chapters") }
            if removeSponsors { args += ["--sponsorblock-remove", "sponsor,selfpromo"] }
        }
        return args
    }

    private static func stamp(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    /// Lit « 83 », « 1:23 » ou « 1:02:03 » ; nil si ce n'est pas un temps.
    static func seconds(from text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var total = 0.0
        for part in parts {
            guard let value = Double(part.replacingOccurrences(of: ",", with: ".")), value >= 0 else { return nil }
            total = total * 60 + value
        }
        return total
    }
}

// MARK: - Bibliothèque

struct LocalSubtitle: Codable, Hashable, Identifiable {
    let code: String
    let file: String
    var id: String { file }
}

struct LibraryItem: Codable, Identifiable, Hashable {
    let id: UUID
    let videoID: String
    var title: String
    var channel: String?
    var duration: Double?
    var summaryText: String?
    let folder: String
    let mediaFile: String
    var thumbFile: String?
    var subtitles: [LocalSubtitle]
    let kind: MediaKind
    let quality: String
    var size: Int64
    let addedAt: Date
    var playable: Bool
    var position: Double = 0
    var lastPlayedAt: Date?
    /// Vrai une fois la vidéo vue jusqu'au bout. Optionnel : absent des bibliothèques plus anciennes.
    var watched: Bool? = nil
    /// Passage téléchargé (« 1:20 – 2:45 ») quand ce n'est pas la vidéo entière. Absent sinon.
    var clip: String? = nil

    var folderURL: URL { URL(fileURLWithPath: folder, isDirectory: true) }
    var mediaURL: URL { folderURL.appendingPathComponent(mediaFile) }
    var images: [URL] {
        var urls: [URL] = []
        if let thumbFile { urls.append(folderURL.appendingPathComponent(thumbFile)) }
        if let remote = URL(string: "https://i.ytimg.com/vi/\(videoID)/mqdefault.jpg") { urls.append(remote) }
        return urls
    }

    var progress: Double? {
        guard let duration, duration > 0, position > 5 else { return nil }
        return min(1, position / duration)
    }
}
