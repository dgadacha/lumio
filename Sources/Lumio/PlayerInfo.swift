import SwiftUI

// Ce que le lecteur affiche par-dessus l'image : le bandeau d'informations qui apparaît quand le
// pointeur bouge (chaîne, titre, actions), et l'écran de pause qui présente la vidéo en détail.
// Tout est dessiné par SwiftUI, sans vue AppKit : rien ici ne gêne la cadence de l'image.

/// Pastille ronde d'une chaîne : son avatar s'il est connu, sinon son initiale sur une teinte stable.
struct ChannelBadge: View {
    let name: String
    let channelID: String?
    var size: CGFloat = 42
    @EnvironmentObject var state: AppState

    private var avatar: URL? {
        channelID.flatMap { state.channelArt["abo-\($0)"]?.avatar }.flatMap(URL.init(string:))
    }

    var body: some View {
        let seed = (channelID ?? name).unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }
        ZStack {
            Circle().fill(Color(hue: Double(seed) / 360, saturation: 0.6, brightness: 0.55))
            Text(String(name.prefix(1)).uppercased())
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundStyle(.white)
            if let avatar {
                RemoteImage(urls: [avatar], placeholder: .clear).clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
    }
}

/// Bandeau du haut, visible avec les commandes : retour, chaîne, titre, puis les actions sur la vidéo.
struct PlayerTopInfo: View {
    @ObservedObject var model: PlayerModel
    let close: () -> Void
    @EnvironmentObject var state: AppState
    @EnvironmentObject var watchLater: WatchLater
    @EnvironmentObject var subscriptions: Subscriptions

    private var media: PlayableMedia { model.media }
    private var video: VideoSummary { media.video }

    /// Ligne de détails : vues, année, définition affichée, vitesse si elle n'est pas normale.
    private var facts: [String] {
        var list: [String] = []
        if media.localPath != nil { list.append(media.detailLine) }
        let views = Fmt.views(video.viewCount)
        if !views.isEmpty { list.append(views) }
        let year = Fmt.year(media.uploadDate)
        if !year.isEmpty { list.append(year) }
        if model.videoHeight > 0 { list.append("\(model.videoHeight)p") }
        if media.isStream { list.append("Streaming") } else if case .library = media.source { list.append("Hors ligne") }
        if model.rate != 1 { list.append("×\(String(format: "%g", model.rate))") }
        return list
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            pill("chevron.left", help: "Fermer le lecteur (Échap)", action: close)

            if let channel = video.channel {
                Button { openChannel() } label: {
                    HStack(spacing: 11) {
                        ChannelBadge(name: channel, channelID: video.channelID)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(channel).font(.system(size: 14.5, weight: .bold)).lineLimit(1)
                            if let followers = video.channelID.flatMap({ state.channelArt["abo-\($0)"]?.followers }) {
                                Text(Fmt.views(followers).replacingOccurrences(of: " vues", with: " abonnés"))
                                    .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.7))
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(video.channelID == nil)
                .help(video.channelID == nil ? channel : "Voir la chaîne (la vidéo continue dans le lecteur réduit)")

                if let channelID = video.channelID {
                    let following = subscriptions.isFollowing(channelID)
                    Button { state.toggleFollow(id: channelID, name: channel); model.pokeControls() } label: {
                        Label(following ? "Abonné" : "S'abonner", systemImage: following ? "checkmark" : "plus")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 11).padding(.vertical, 6)
                            .foregroundStyle(following ? Color.white : Color.black)
                            .background(following ? Color.white.opacity(0.18) : Color.white, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 30)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(video.title).font(.system(size: 16, weight: .bold)).lineLimit(1)
                if !facts.isEmpty {
                    Text(facts.joined(separator: "  ·  "))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }
            .shadow(color: .black.opacity(0.6), radius: 4)

            Spacer(minLength: 12)

            if media.isStream {
                let saved = watchLater.contains(video.id)
                pill(saved ? "bookmark.fill" : "bookmark", help: saved ? "Retirer de « À regarder plus tard »" : "À regarder plus tard") {
                    state.toggleLater(video)
                }
                pill("arrow.down.to.line", help: "Télécharger et infos (la vidéo continue dans le lecteur réduit)") {
                    if model.miniAvailable { model.openMini() } else { close() }
                    state.detail = video
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.leading, 20)
        .padding(.trailing, 22)
        .padding(.top, 34)
        .padding(.bottom, 44)
        .background(LinearGradient(colors: [.black.opacity(0.78), .black.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom))
    }

    /// Ouvre la page de la chaîne sans couper la vidéo, qui passe dans le lecteur réduit.
    private func openChannel() {
        guard let channelID = video.channelID, let channel = video.channel else { return }
        if model.miniAvailable { model.openMini() } else { close() }
        state.openChannel(id: channelID, name: channel)
    }

    private func pill(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            model.pokeControls()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.14), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.18)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Écran de pause : après un instant d'arrêt, la vidéo se présente (titre, chaîne, chapitre,
/// résumé, temps restant) et propose la suite. Un clic n'importe où reprend la lecture.
struct PlayerPauseInfo: View {
    @ObservedObject var model: PlayerModel
    /// Résumé de l'épisode ou du film, pour un fichier du disque.
    let localOverview: String?
    /// Vidéo qui suivra (tête de la file d'attente, ou suite de la liste d'origine).
    var next: VideoSummary? = nil
    let playNext: (VideoSummary) -> Void

    private var media: PlayableMedia { model.media }

    private var remaining: String {
        let left = max(model.duration - model.time, 0)
        guard left > 1 else { return "" }
        let end = Date().addingTimeInterval(left / Double(max(model.rate, 0.25)))
        return "Reste \(Fmt.longDuration(left)) · fin vers \(end.formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [.black.opacity(0.82), .black.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing)
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 12) {
                Text("EN PAUSE")
                    .font(.system(size: 11.5, weight: .heavy))
                    .kerning(3)
                    .foregroundStyle(Theme.accent)
                Text(media.video.title)
                    .font(.system(size: 36, weight: .heavy))
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 10) {
                    if let channel = media.video.channel {
                        ChannelBadge(name: channel, channelID: media.video.channelID, size: 28)
                        Text(channel).font(.system(size: 14.5, weight: .semibold))
                    } else {
                        Text(media.detailLine).font(.system(size: 14.5, weight: .semibold))
                    }
                }
                if let chapter = model.chapter(at: model.time) {
                    Label(chapter.title, systemImage: "bookmark.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
                if let text = (media.about ?? localOverview)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                    Text(text)
                        .font(.system(size: 13.5))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineSpacing(3)
                        .lineLimit(4)
                }
                if !remaining.isEmpty {
                    Text(remaining)
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 2)
                }
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 8)
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.leading, 56)
            .padding(.bottom, 150)
            .allowsHitTesting(false)

            if let next {
                Button { playNext(next) } label: {
                    HStack(spacing: 12) {
                        Color.clear.frame(width: 128, height: 72)
                            .overlay(RemoteImage(urls: next.cardImages))
                            .overlay(Image(systemName: "play.fill").font(.system(size: 18)).shadow(radius: 6))
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("À SUIVRE").font(.system(size: 10, weight: .heavy)).kerning(1.6).foregroundStyle(.white.opacity(0.65))
                            Text(next.title).font(.system(size: 13, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                            Text(next.channel ?? "").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                        }
                        .frame(width: 190, alignment: .leading)
                    }
                    .foregroundStyle(.white)
                    .padding(10)
                    .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.16)))
                    .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 28)
                .padding(.bottom, 150)
            }
        }
    }
}
