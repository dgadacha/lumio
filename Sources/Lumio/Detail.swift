import SwiftUI
import VideoToolbox

/// Fiche d'une vidéo : infos, puis choix du format, de la résolution et des sous-titres.
struct DetailOverlay: View {
    let video: VideoSummary
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var downloads: DownloadManager
    @EnvironmentObject var watchLater: WatchLater
    @EnvironmentObject var queue: PlayQueue
    @EnvironmentObject var subscriptions: Subscriptions

    @State private var detail: VideoDetail?
    @State private var error: String?
    @State private var options = DownloadOptions()
    /// Téléchargement d'un passage : les deux bornes telles que saisies (« 1:20 », « 83 »…).
    @State private var clipOn = Self.testClip != nil
    @State private var clipStart = Self.testClip?.first ?? "0:00"
    @State private var clipEnd = Self.testClip?.last ?? ""
    /// Sous le pilote de test, LUMIO_DEBUG_CLIP=« début-fin » ouvre la fiche avec ce passage saisi.
    private static let testClip: [String]? = {
        let environment = ProcessInfo.processInfo.environment
        guard environment["LUMIO_DEBUG"] != nil, let raw = environment["LUMIO_DEBUG_CLIP"] else { return nil }
        let parts = raw.split(separator: "-").map(String.init)
        return parts.count == 2 ? parts : nil
    }()
    @State private var expanded = false
    @State private var showAllAuto = false
    @State private var subtitleFilter = ""

    private static let av1Hardware = VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)
    private static let commonLanguages = ["fr", "en", "es", "de", "it", "pt", "ja", "ko", "zh-Hans", "ar"]

    var body: some View {
        GeometryReader { geo in
          ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture { state.detail = nil }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    VStack(alignment: .leading, spacing: 26) {
                        about
                        Divider().overlay(Color.white.opacity(0.12))
                        if let detail {
                            optionsPanel(detail)
                        } else if let error {
                            EmptyState(symbol: "exclamationmark.triangle", title: L("Formats indisponibles"), message: error,
                                       actionTitle: L("Réessayer")) { Task { await load() } }
                        } else {
                            HStack(spacing: 10) {
                                ProgressView().controlSize(.small)
                                Text(L("Analyse des formats disponibles…")).foregroundStyle(Theme.dim)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                        }
                    }
                    .padding(.horizontal, 40)
                    .padding(.top, 8)
                    .padding(.bottom, 34)
                }
                .frame(width: 880)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.7), radius: 40, y: 20)
                // Un clic dans le panneau ne doit pas remonter jusqu'à la zone qui ferme la fiche.
                .onTapGesture {}
                .padding(.vertical, 44)
                // La zone de défilement couvre toute la fenêtre : c'est elle, et non le fond placé
                // derrière, qui reçoit les clics autour du panneau. Elle ferme donc la fiche.
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture { state.detail = nil }
            }
          }
        }
        .task { await load() }
        .onExitCommand { state.detail = nil }
    }

    private func load() async {
        error = nil
        do {
            let loaded = try await state.loadDetail(video)
            detail = loaded
            applyDefaults(loaded)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func applyDefaults(_ detail: VideoDetail) {
        guard let top = detail.heights.first else {
            options.kind = .audio
            return
        }
        let preferred = UserDefaults.standard.integer(forKey: "defaultHeight")
        let cap = preferred > 0 ? preferred : 1080
        options.height = detail.heights.first { $0 <= cap } ?? top
        options.codec = bestCodec(detail, at: options.height)
    }

    private func bestCodec(_ detail: VideoDetail, at height: Int) -> VCodec {
        let available = detail.codecs(at: height)
        if available.contains(.h264) { return .h264 }
        if available.contains(.av1), Self.av1Hardware { return .av1 }
        return available.contains(.vp9) ? .vp9 : (available.first ?? .h264)
    }

    private func playsInApp(_ codec: VCodec) -> Bool {
        codec == .h264 || (codec == .av1 && Self.av1Hardware)
    }

    // MARK: En-tête

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urls: video.heroImages)
            LinearGradient(colors: [.clear, Theme.surface.opacity(0.5), Theme.surface], startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 14) {
                Text(detail?.summary.title ?? video.title)
                    .font(.system(size: 30, weight: .heavy))
                    .lineLimit(3)
                    .shadow(color: .black.opacity(0.7), radius: 8)
                if let owned = library.item(forVideo: video.id) {
                    HStack(spacing: 12) {
                        Button { state.play(owned) } label: {
                            Label(owned.playable ? (owned.progress != nil ? L("Reprendre") : L("Lecture")) : L("Ouvrir"), systemImage: "play.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        Label(L("Disponible hors ligne · {0}", owned.quality), systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.green)
                    }
                } else {
                    HStack(spacing: 12) {
                        WatchButton(video: detail?.summary ?? video)
                        Text(L("Lecture immédiate, sans téléchargement (1080p au plus)"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8))
                            .shadow(color: .black.opacity(0.7), radius: 4)
                    }
                }
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 20)
        }
        .frame(height: 430)
        .clipped()
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 8) {
                let current = detail?.summary ?? video
                IconButton(symbol: watchLater.contains(video.id) ? "bookmark.fill" : "bookmark", size: 14) {
                    state.toggleLater(current)
                }
                .help(watchLater.contains(video.id) ? L("Retirer de « À regarder plus tard »") : L("À regarder plus tard"))
                IconButton(symbol: queue.contains(video.id) ? "text.badge.checkmark" : "text.badge.plus", size: 14) {
                    state.toggleQueue(current)
                }
                .help(queue.contains(video.id) ? L("Retirer de la file d'attente") : L("Ajouter à la file d'attente"))
                IconButton(symbol: "xmark", size: 14, focusable: false) { state.detail = nil }
            }
            .padding(16)
        }
    }

    private var about: some View {
        let summary = detail?.summary ?? video
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let year = detail.map({ Fmt.year($0.uploadDate) }), !year.isEmpty {
                    Text(year).foregroundStyle(.green).fontWeight(.bold)
                }
                Text(Fmt.longDuration(summary.duration))
                if let top = detail?.heights.first, let tag = VideoDetail.heightTag(top) {
                    Text(tag)
                        .font(.system(size: 10.5, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.white.opacity(0.5)))
                }
                Text(Fmt.views(summary.viewCount)).foregroundStyle(Theme.dim)
                Spacer()
                if let channel = summary.channel {
                    if let channelID = summary.channelID {
                        Button { state.openChannel(id: channelID, name: channel) } label: {
                            HStack(spacing: 4) {
                                Text(channel).fontWeight(.semibold)
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.dim)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(L("Voir la chaîne"))
                    } else {
                        Text(channel).fontWeight(.semibold)
                    }
                    if let channelID = summary.channelID {
                        let following = subscriptions.isFollowing(channelID)
                        Button(following ? L("Abonné") : L("S'abonner")) { state.toggleFollow(id: channelID, name: channel) }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .foregroundStyle(following ? Color.white : Color.black)
                            .background(following ? Color.white.opacity(0.16) : Color.white, in: Capsule())
                    }
                }
            }
            .font(.system(size: 13.5))

            if let description = detail?.description, !description.isEmpty {
                Text(description)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.82))
                    .lineSpacing(3)
                    .lineLimit(expanded ? nil : 3)
                    .textSelection(.enabled)
                Button(expanded ? L("Réduire") : L("Lire la suite")) { expanded.toggle() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.dim)
            }
        }
    }

    // MARK: Options

    @ViewBuilder
    private func optionsPanel(_ detail: VideoDetail) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(L("Télécharger")).font(.system(size: 21, weight: .bold))

            section(L("Type")) {
                HStack(spacing: 8) {
                    Chip(label: L("Vidéo"), selected: options.kind == .video, enabled: !detail.heights.isEmpty) { options.kind = .video }
                    Chip(label: L("Audio seul"), selected: options.kind == .audio) { options.kind = .audio }
                }
            }

            if options.kind == .video {
                section(L("Résolution")) {
                    FlowLayout {
                        ForEach(detail.heights, id: \.self) { height in
                            Chip(label: detail.heightLabel(height), detail: VideoDetail.heightTag(height),
                                 selected: options.height == height) {
                                options.height = height
                                if !detail.codecs(at: height).contains(options.codec) {
                                    options.codec = bestCodec(detail, at: height)
                                }
                            }
                        }
                    }
                }
                section(L("Format"), note: playsInApp(options.codec)
                        ? L("Lisible dans le lecteur intégré.")
                        : L("Ce codec n'est pas lu par macOS : la vidéo s'ouvrira dans votre lecteur par défaut (VLC, IINA…).")) {
                    HStack(spacing: 8) {
                        ForEach(VCodec.allCases, id: \.self) { codec in
                            Chip(label: "\(codec.label) · \(codec.container.uppercased())",
                                 detail: codec == .h264 ? L("compatible partout") : (codec == .av1 ? L("plus léger") : L("jusqu'à la 4K")),
                                 selected: options.codec == codec,
                                 enabled: detail.codecs(at: options.height).contains(codec)) { options.codec = codec }
                        }
                    }
                }
            } else {
                section(L("Format audio")) {
                    HStack(spacing: 8) {
                        ForEach(AudioFormat.allCases, id: \.self) { format in
                            Chip(label: format.label, detail: format.detail, selected: options.audioFormat == format) {
                                options.audioFormat = format
                            }
                        }
                    }
                }
            }

            if !detail.audioLanguages.isEmpty {
                section(L("Piste audio")) {
                    FlowLayout {
                        Chip(label: L("Originale"), selected: options.audioLanguage == nil) { options.audioLanguage = nil }
                        ForEach(detail.audioLanguages, id: \.self) { code in
                            Chip(label: Fmt.language(code), selected: options.audioLanguage == code) { options.audioLanguage = code }
                        }
                    }
                }
            }

            clipSection(detail)

            if !clipOn { subtitleSection(detail) }

            section(L("Options")) {
                VStack(alignment: .leading, spacing: 9) {
                    if clipOn {
                        Toggle(L("Intégrer la miniature et les métadonnées"), isOn: $options.embedMetadata)
                    } else {
                    if options.kind == .video, !options.subtitles.isEmpty {
                        Toggle(L("Intégrer aussi les sous-titres dans le fichier vidéo"), isOn: $options.embedSubtitles)
                    }
                    Toggle(L("Intégrer la miniature et les métadonnées"), isOn: $options.embedMetadata)
                    if detail.chapterCount > 0 {
                        Toggle(L("Conserver les {0} chapitres", detail.chapterCount), isOn: $options.embedChapters)
                    }
                    Toggle(L("Retirer les segments sponsorisés (SponsorBlock)"), isOn: $options.removeSponsors)
                    }
                }
                .toggleStyle(.checkbox)
                .font(.system(size: 13))
            }

            footer(detail)
        }
    }

    private func subtitleSection(_ detail: VideoDetail) -> some View {
        let original = detail.autoSubtitles.filter { $0.code.hasSuffix("-orig") }
        let common = detail.autoSubtitles.filter { Self.commonLanguages.contains($0.code) }
        let shownAuto: [SubTrack] = {
            if !subtitleFilter.isEmpty {
                return detail.autoSubtitles.filter {
                    $0.name.localizedCaseInsensitiveContains(subtitleFilter) || $0.code.localizedCaseInsensitiveContains(subtitleFilter)
                }
            }
            if showAllAuto { return detail.autoSubtitles }
            var seen = Set<String>()
            return (original + common + options.subtitles.filter(\.auto)).filter { seen.insert($0.id).inserted }
        }()

        return section(L("Sous-titres"), note: detail.subtitles.isEmpty && detail.autoSubtitles.isEmpty
                       ? L("Aucun sous-titre n'est proposé pour cette vidéo.") : nil) {
            VStack(alignment: .leading, spacing: 12) {
                if !detail.subtitles.isEmpty {
                    FlowLayout {
                        ForEach(detail.subtitles) { track in subtitleChip(track) }
                    }
                }
                if !detail.autoSubtitles.isEmpty {
                    HStack(spacing: 10) {
                        Text(L("Générés automatiquement")).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.dim)
                        if showAllAuto || !subtitleFilter.isEmpty || detail.autoSubtitles.count > shownAuto.count {
                            TextField(L("Filtrer les {0} langues", detail.autoSubtitles.count), text: $subtitleFilter)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .padding(.horizontal, 9)
                                .frame(width: 190, height: 24)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
                        }
                        if detail.autoSubtitles.count > shownAuto.count || showAllAuto {
                            Button(showAllAuto ? L("Réduire") : L("Toutes les langues")) { showAllAuto.toggle() }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.dim)
                        }
                    }
                    FlowLayout {
                        ForEach(shownAuto) { track in subtitleChip(track) }
                    }
                }
            }
        }
    }

    private func subtitleChip(_ track: SubTrack) -> some View {
        Chip(label: track.name, detail: track.code.hasSuffix("-orig") ? L("langue d'origine") : nil,
             selected: options.subtitles.contains(track)) {
            if options.subtitles.contains(track) { options.subtitles.remove(track) } else { options.subtitles.insert(track) }
        }
    }

    /// Le passage saisi, s'il est valable pour cette vidéo.
    private func clipRange(_ detail: VideoDetail) -> ClosedRange<Double>? {
        guard let start = DownloadOptions.seconds(from: clipStart), let end = DownloadOptions.seconds(from: clipEnd),
              end - start >= 1 else { return nil }
        if let duration = detail.summary.duration, duration > 0, end > duration + 0.5 { return nil }
        return start...end
    }

    /// Les options telles qu'elles partiront : le passage n'y figure que s'il est demandé et valable.
    private func chosen(_ detail: VideoDetail) -> DownloadOptions {
        var result = options
        result.clip = clipOn ? clipRange(detail) : nil
        return result
    }

    private func clipSection(_ detail: VideoDetail) -> some View {
        let range = clipRange(detail)
        let note: String? = !clipOn ? nil
            : range.map { L("Passage de {0}, téléchargé sans sous-titres ni chapitres. La coupe à la seconde près demande un réencodage, plus long qu'un téléchargement simple.", Fmt.clock($0.upperBound - $0.lowerBound)) }
            ?? L("Indiquez un début et une fin dans la vidéo, par exemple 1:20 et 2:45 (durée : {0}).", Fmt.duration(detail.summary.duration))
        return section(L("Passage"), note: note) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Chip(label: L("Vidéo entière"), selected: !clipOn) { clipOn = false }
                    Chip(label: L("Un passage"), selected: clipOn) {
                        if clipEnd.isEmpty { clipEnd = Fmt.clock(detail.summary.duration ?? 0) }
                        clipOn = true
                    }
                }
                if clipOn {
                    HStack(spacing: 10) {
                        clipField(L("Début"), text: $clipStart)
                        Text("→").foregroundStyle(Theme.dim)
                        clipField(L("Fin"), text: $clipEnd)
                    }
                }
            }
        }
    }

    private func clipField(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 12.5)).foregroundStyle(Theme.dim)
            TextField("0:00", text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 13).monospacedDigit())
                .multilineTextAlignment(.center)
                .frame(width: 78, height: 30)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .stroke(DownloadOptions.seconds(from: text.wrappedValue) == nil ? Theme.accent : Color.white.opacity(0.25)))
        }
    }

    private func footer(_ detail: VideoDetail) -> some View {
        let options = chosen(detail)
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text([options.subtitles.isEmpty || options.clip != nil ? options.qualityLabel : L("{0} · {1} sous-titre(s)", options.qualityLabel, options.subtitles.count), options.clipLabel].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 14, weight: .bold))
                let size = Fmt.bytes(detail.estimatedDownload(options))
                Text(size.isEmpty ? L("Taille inconnue avant téléchargement") : L("Environ {0}", size))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
            }
            Spacer()
            if let job = downloads.job(forVideo: video.id) {
                ActiveJobBadge(job: job)
            } else {
                Button {
                    downloads.enqueue(video: video, detail: detail, options: options)
                } label: {
                    Label(library.item(forVideo: video.id) == nil ? L("Télécharger") : L("Télécharger à nouveau"), systemImage: "arrow.down.to.line")
                }
                .buttonStyle(PrimaryButtonStyle(fill: Theme.accent, text: .white))
                .disabled(state.engine.path == nil || (clipOn && options.clip == nil))
                .opacity(clipOn && options.clip == nil ? 0.4 : 1)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    private func section<Content: View>(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .heavy))
                .kerning(1.4)
                .foregroundStyle(Theme.faint)
            content()
            if let note {
                Text(note).font(.system(size: 12)).foregroundStyle(Theme.dim)
            }
        }
    }
}

struct ActiveJobBadge: View {
    @ObservedObject var job: DownloadJob
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 12) {
            ProgressView(value: job.fraction).tint(Theme.accent).frame(width: 150)
            Text(job.state == .running ? L("{0} %", Int(job.fraction * 100)) : job.stage)
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.dim)
                .lineLimit(1)
            Button(L("Voir")) {
                state.detail = nil
                state.tab = .downloads
            }
            .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.2), text: .white))
        }
    }
}
