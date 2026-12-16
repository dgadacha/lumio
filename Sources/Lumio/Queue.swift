import SwiftUI

/// Panneau de la file d'attente : ce qui sera lu à la suite, dans l'ordre, avec de quoi le réordonner.
/// Il se parcourt aux flèches comme une fiche (Entrée lit la ligne, Échap referme).
struct QueuePanel: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var queue: PlayQueue

    private var summary: String {
        let total = queue.videos.reduce(0.0) { $0 + ($1.duration ?? 0) }
        let count = queue.videos.count > 1 ? L("{0} vidéos", queue.videos.count) : L("{0} vidéo", queue.videos.count)
        return total > 0 ? "\(count) · \(Fmt.longDuration(total))" : count
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.72).ignoresSafeArea().onTapGesture { state.queueOpen = false }

                VStack(alignment: .leading, spacing: 0) {
                    header
                    if queue.videos.isEmpty {
                        empty
                    } else {
                        ScrollView {
                            VStack(spacing: 2) {
                                ForEach(Array(queue.videos.enumerated()), id: \.element.id) { index, video in
                                    QueueRow(video: video, index: index, last: index == queue.videos.count - 1)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                    }
                }
                .frame(width: 720)
                .frame(maxHeight: min(geo.size.height - 88, 760))
                .fixedSize(horizontal: false, vertical: true)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.1)))
                .shadow(color: .black.opacity(0.7), radius: 40, y: 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("File d'attente")).font(.system(size: 24, weight: .heavy))
                Text(queue.videos.isEmpty ? L("Les vidéos ajoutées ici s'enchaînent toutes seules.") : summary)
                    .font(.system(size: 13)).foregroundStyle(Theme.dim)
            }
            Spacer()
            if !queue.videos.isEmpty {
                Button { Task { await state.playQueueHead() } } label: { Label(L("Tout lire"), systemImage: "play.fill") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(state.streamLoading != nil)
                Button(L("Vider")) {
                    let before = queue.videos
                    queue.clear()
                    state.show(toast: L("File d'attente vidée")) { [weak state] in state?.queue.restore(before) }
                }
                .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.14), text: .white))
            }
            IconButton(symbol: "xmark", size: 14, focusable: false) { state.queueOpen = false }
                .help(L("Fermer (Échap)"))
        }
        .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 16)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1) }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.line.first.and.arrowtriangle.forward")
                .font(.system(size: 30)).foregroundStyle(Theme.faint)
            Text(L("Rien à lire ensuite")).font(.system(size: 16, weight: .bold))
            Text(L("Ajoutez une vidéo depuis sa carte (clic droit ou bouton au survol), depuis sa fiche, ou depuis le téléphone avec le bouton +."))
                .font(.system(size: 13)).foregroundStyle(Theme.dim)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 54)
    }
}

private struct QueueRow: View {
    let video: VideoSummary
    let index: Int
    let last: Bool
    @EnvironmentObject var state: AppState
    @EnvironmentObject var queue: PlayQueue
    @State private var hover = false

    var body: some View {
        HStack(spacing: 14) {
            Text("\(index + 1)")
                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(index == 0 ? Theme.accent : Theme.faint)
                .frame(width: 24)

            Button { Task { await state.watch(video) } } label: {
                HStack(spacing: 14) {
                    Color.clear.frame(width: 128, height: 72)
                        .overlay(RemoteImage(urls: video.cardImages))
                        .overlay(alignment: .bottomTrailing) {
                            if let duration = video.duration, duration > 0 {
                                Text(Fmt.duration(duration))
                                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                    .padding(.horizontal, 4).padding(.vertical, 1)
                                    .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 3))
                                    .padding(5)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                    VStack(alignment: .leading, spacing: 4) {
                        if index == 0 {
                            Text(L("À SUIVRE")).font(.system(size: 10, weight: .heavy)).kerning(1.4).foregroundStyle(Theme.accent)
                        }
                        Text(video.title).font(.system(size: 14, weight: .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        Text(video.channel ?? "").font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Lire maintenant"))
            .keyFocusable(radius: 6) { Task { await state.watch(video) } }

            HStack(spacing: 6) {
                IconButton(symbol: "chevron.up", size: 12, focusable: index > 0) { queue.move(video.id, by: -1) }
                    .opacity(index > 0 ? 1 : 0.25).disabled(index == 0)
                    .help(L("Monter"))
                IconButton(symbol: "chevron.down", size: 12, focusable: !last) { queue.move(video.id, by: 1) }
                    .opacity(last ? 0.25 : 1).disabled(last)
                    .help(L("Descendre"))
                IconButton(symbol: "xmark", size: 12) { state.dequeue(video) }
                    .help(L("Retirer de la file"))
            }
        }
        .padding(.vertical, 8).padding(.horizontal, 10)
        .background(Color.white.opacity(hover ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
        .onHover { hover = $0 && !FocusNav.shared.pointerParked }
    }
}
