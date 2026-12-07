import SwiftUI
import AppKit
import Combine

// Tout ce qui fait circuler dans l'app : l'historique des pages (retour, suivant), la mémoire du
// défilement, le routage des touches du clavier, le parcours des cartes aux flèches et les messages
// brefs avec annulation.

// MARK: - Historique des pages

/// Ce qui est affiché à un instant donné. La « page » (onglet, catégorie, recherche) fait une entrée
/// d'historique ; la fiche ouverte par-dessus est mémorisée avec elle, sans compter pour une page.
struct Route: Equatable {
    var tab: AppState.Tab = .home
    var category: Category?
    var searchedQuery = ""
    var results: [VideoSummary] = []
    var detail: VideoSummary?
    var localSeries: LocalSeries?
    var localMovie: LocalMovie?
    var animeDetail: Anime?

    func samePage(as other: Route) -> Bool {
        tab == other.tab && category?.id == other.category?.id && (tab != .search || searchedQuery == other.searchedQuery)
    }
}

extension AppState {
    var currentRoute: Route {
        Route(tab: tab, category: tab == .categories ? category : nil, searchedQuery: searchedQuery, results: results,
              detail: detail, localSeries: localSeries, localMovie: localMovie, animeDetail: animeDetail)
    }

    /// Suit les changements de page. Plusieurs modifications faites d'un même geste (fermer la fiche,
    /// changer d'onglet, ouvrir une chaîne) arrivent ensemble et ne font qu'une entrée.
    func startRouteTracking() {
        settledRoute = currentRoute
        routeWatch = objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.routeMayHaveChanged() }
    }

    private func routeMayHaveChanged() {
        let now = currentRoute
        guard now != settledRoute else { return }
        if !restoringRoute, !now.samePage(as: settledRoute) {
            backStack.append(settledRoute)
            if backStack.count > 60 { backStack.removeFirst() }
            forwardStack = []
            syncHistoryFlags()
        }
        settledRoute = now
    }

    private func syncHistoryFlags() {
        if canGoBack != !backStack.isEmpty { canGoBack = !backStack.isEmpty }
        if canGoForward != !forwardStack.isEmpty { canGoForward = !forwardStack.isEmpty }
    }

    func goBack() {
        guard let target = backStack.popLast() else { return }
        forwardStack.append(currentRoute)
        apply(target)
    }

    func goForward() {
        guard let target = forwardStack.popLast() else { return }
        backStack.append(currentRoute)
        apply(target)
    }

    private func apply(_ route: Route) {
        restoringRoute = true
        settledRoute = route
        FocusNav.shared.clear()
        tab = route.tab
        if route.tab == .categories { category = route.category }
        if route.tab == .search {
            cancelSearch()
            query = route.searchedQuery
            searchedQuery = route.searchedQuery
            results = route.results
        }
        detail = route.detail
        localSeries = route.localSeries
        localMovie = route.localMovie
        animeDetail = route.animeDetail
        syncHistoryFlags()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.restoringRoute = false }
    }
}

// MARK: - Mémoire du défilement

/// Posée dans le contenu d'une zone de défilement, retient où l'on en était pour y revenir quand la
/// page est rouverte (retour arrière, changement d'onglet).
struct ScrollMemory: NSViewRepresentable {
    let key: String

    @MainActor static var offsets: [String: CGFloat] = [:]

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.key = key
        return probe
    }

    func updateNSView(_ probe: Probe, context: Context) {}

    final class Probe: NSView {
        var key = ""
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.attach() }
        }

        private func attach() {
            guard window != nil, let scroll = enclosingScrollView else { return }
            let target = ScrollMemory.offsets[key] ?? 0
            if target > 1 { restore(target, in: scroll, tries: 12) } else { watch(scroll) }
        }

        /// Le contenu se construit au fil du défilement : on réessaie tant qu'il n'est pas assez haut.
        private func restore(_ target: CGFloat, in scroll: NSScrollView, tries: Int) {
            guard window != nil, let document = scroll.documentView else { return }
            let clip = scroll.contentView
            let limit = max(document.frame.height - clip.bounds.height, 0)
            clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: min(target, limit)))
            scroll.reflectScrolledClipView(clip)
            if limit < target, tries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                    self?.restore(target, in: scroll, tries: tries - 1)
                }
            } else {
                watch(scroll)
            }
        }

        private func watch(_ scroll: NSScrollView) {
            guard observer == nil else { return }
            let clip = scroll.contentView
            clip.postsBoundsChangedNotifications = true
            let key = key
            observer = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: clip, queue: .main
            ) { [weak clip] _ in
                guard let clip, clip.window != nil else { return }
                let y = clip.bounds.origin.y
                MainActor.assumeIsolated { ScrollMemory.offsets[key] = y }
            }
        }
    }
}

extension View {
    /// Retient la position de défilement de la zone qui contient cette vue.
    func scrollMemory(_ key: String) -> some View {
        background(ScrollMemory(key: key).frame(width: 0, height: 0))
    }
}

// MARK: - Parcours des cartes au clavier

/// Registre des cartes visibles : leur place à l'écran et ce que font Entrée et Espace dessus.
@MainActor
final class FocusNav: ObservableObject {
    static let shared = FocusNav()

    struct Entry {
        var frame: CGRect
        var activate: () -> Void
        var play: (() -> Void)?
    }

    enum Direction { case left, right, up, down }

    @Published private(set) var focused: UUID?
    /// Tant que la télécommande navigue, un pointeur posé sur les cartes n'efface pas la sélection.
    var remoteUntil = Date.distantPast
    var remoteNavigating: Bool { Date() < remoteUntil }
    private var entries: [UUID: Entry] = [:]

    func register(_ key: UUID, frame: CGRect, activate: @escaping () -> Void, play: (() -> Void)?) {
        entries[key] = Entry(frame: frame, activate: activate, play: play)
    }

    func remove(_ key: UUID) {
        entries[key] = nil
        if focused == key { focused = nil }
    }

    func clear() {
        if focused != nil { focused = nil }
    }

    var hasFocus: Bool { focused != nil }

    func activate() -> Bool {
        guard let focused, let entry = entries[focused] else { return false }
        entry.activate()
        return true
    }

    func play() -> Bool {
        guard let focused, let entry = entries[focused] else { return false }
        (entry.play ?? entry.activate)()
        return true
    }

    /// Déplace la sélection vers la carte voisine. Renvoie faux s'il n'y a aucune carte à l'écran.
    @discardableResult
    func move(_ direction: Direction, retry: Bool = true) -> Bool {
        guard let window = Self.mainWindow, let content = window.contentView else { return false }
        let visible = CGRect(x: 0, y: 0, width: content.bounds.width, height: content.bounds.height)
        let shown = entries.filter { $0.value.frame.intersects(visible) && $0.value.frame.width > 20 }
        guard !shown.isEmpty else { return false }

        guard let current = focused.flatMap({ entries[$0] }), let currentKey = focused else {
            // Première flèche : la première carte entièrement visible sous la barre du haut.
            let start = shown
                .filter { $0.value.frame.minY >= 64 && $0.value.frame.maxY <= visible.maxY && $0.value.frame.minX >= 0 }
                .min { ($0.value.frame.minY, $0.value.frame.minX) < ($1.value.frame.minY, $1.value.frame.minX) }
                ?? shown.min { ($0.value.frame.minY, $0.value.frame.minX) < ($1.value.frame.minY, $1.value.frame.minX) }
            if let start { focus(start.key) }
            return true
        }

        let from = current.frame
        let others = shown.filter { $0.key != currentKey }
        var best: UUID?
        switch direction {
        case .left, .right:
            let sign: CGFloat = direction == .right ? 1 : -1
            best = others
                .filter { abs($0.value.frame.midY - from.midY) < from.height * 0.5 && ($0.value.frame.midX - from.midX) * sign > 8 }
                .min { abs($0.value.frame.midX - from.midX) < abs($1.value.frame.midX - from.midX) }?.key
        case .up, .down:
            let sign: CGFloat = direction == .down ? 1 : -1
            let ahead = others.filter { ($0.value.frame.midY - from.midY) * sign > from.height * 0.5 }
            if let nearest = ahead.map({ abs($0.value.frame.midY - from.midY) }).min() {
                // La rangée la plus proche, puis dans celle-ci la carte la mieux alignée.
                best = ahead
                    .filter { abs($0.value.frame.midY - from.midY) < nearest + 40 }
                    .min { abs($0.value.frame.midX - from.midX) < abs($1.value.frame.midX - from.midX) }?.key
            }
        }
        if let best {
            focus(best)
        } else if retry, direction == .up || direction == .down {
            // Les rangées hors écran ne sont pas encore construites : on fait défiler, puis on réessaie.
            Self.scrollPage(by: direction == .down ? 0.55 : -0.55, in: content)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.move(direction, retry: false) }
        }
        return true
    }

    private func focus(_ key: UUID) {
        focused = key
        guard let frame = entries[key]?.frame, let content = Self.mainWindow?.contentView else { return }
        Self.reveal(frame, in: content)
    }

    // MARK: Défilement

    static var mainWindow: NSWindow? {
        NSApp.windows.first { !($0 is NSPanel) && $0.contentView != nil && $0.isVisible && $0.canBecomeMain }
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        var found: [NSScrollView] = []
        if let scroll = view as? NSScrollView { found.append(scroll) }
        for child in view.subviews { found += scrollViews(in: child) }
        return found
    }

    /// Fait défiler les zones qui contiennent la carte, jusqu'à ce qu'elle soit entièrement visible.
    private static func reveal(_ frame: CGRect, in content: NSView) {
        // Les coordonnées de SwiftUI partent du coin haut gauche de la fenêtre, celles d'AppKit du bas.
        let inWindow = CGRect(x: frame.minX, y: content.bounds.height - frame.maxY, width: frame.width, height: frame.height)
        for scroll in scrollViews(in: content) {
            guard let document = scroll.documentView, scroll.window != nil else { continue }
            let area = scroll.convert(scroll.bounds, to: nil)
            guard area.intersects(inWindow) else { continue }
            let target = document.convert(inWindow, from: nil)
            let clip = scroll.contentView
            let seen = clip.bounds
            var origin = seen.origin
            if document.frame.width > seen.width + 1 {
                let margin: CGFloat = 60
                if target.minX < seen.minX + margin { origin.x = target.minX - margin }
                else if target.maxX > seen.maxX - margin { origin.x = target.maxX + margin - seen.width }
                origin.x = min(max(origin.x, 0), document.frame.width - seen.width)
            }
            if document.frame.height > seen.height + 1 {
                // Marge haute plus large : la barre de l'app recouvre le haut de la page.
                let top: CGFloat = 110, bottom: CGFloat = 90
                let (near, far) = document.isFlipped ? (top, bottom) : (bottom, top)
                if target.minY < seen.minY + near { origin.y = target.minY - near }
                else if target.maxY > seen.maxY - far { origin.y = target.maxY + far - seen.height }
                origin.y = min(max(origin.y, 0), max(document.frame.height - seen.height, 0))
            }
            guard origin != seen.origin else { continue }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                clip.animator().setBoundsOrigin(origin)
            }
            scroll.reflectScrolledClipView(clip)
        }
    }

    /// Position de défilement de la zone principale de la page (pour le pilote de test).
    static func pageOffset() -> CGFloat? {
        guard let content = mainWindow?.contentView else { return nil }
        return scrollViews(in: content)
            .filter { ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 1 && $0.window != nil }
            .max { $0.frame.height * $0.frame.width < $1.frame.height * $1.frame.width }?.contentView.bounds.origin.y
    }

    var debugSummary: String {
        "cartes=\(entries.count) sélection=\(focused.flatMap { entries[$0] }.map { "(\(Int($0.frame.minX)),\(Int($0.frame.minY)))" } ?? "aucune")"
    }

    static func scrollPage(by fraction: CGFloat, in content: NSView) {
        let vertical = scrollViews(in: content)
            .filter { ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 1 && $0.window != nil }
            .max { $0.frame.height * $0.frame.width < $1.frame.height * $1.frame.width }
        guard let scroll = vertical, let document = scroll.documentView else { return }
        let clip = scroll.contentView
        var origin = clip.bounds.origin
        origin.y += clip.bounds.height * fraction * (document.isFlipped ? 1 : -1)
        origin.y = min(max(origin.y, 0), max(document.frame.height - clip.bounds.height, 0))
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            clip.animator().setBoundsOrigin(origin)
        }
        scroll.reflectScrolledClipView(clip)
    }
}

/// Inscrit une carte au parcours clavier et dessine son contour quand elle est sélectionnée.
struct KeyFocusable: ViewModifier {
    var radius: CGFloat = 6
    let activate: () -> Void
    var play: (() -> Void)? = nil
    @State private var key = UUID()
    @ObservedObject private var nav = FocusNav.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: radius + 3)
                    .stroke(Color.white, lineWidth: 3)
                    .padding(-5)
                    .opacity(nav.focused == key ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                nav.register(key, frame: frame, activate: activate, play: play)
            }
            .onDisappear { nav.remove(key) }
    }
}

extension View {
    func keyFocusable(radius: CGFloat = 6, activate: @escaping () -> Void, play: (() -> Void)? = nil) -> some View {
        modifier(KeyFocusable(radius: radius, activate: activate, play: play))
    }
}

// MARK: - Routage des touches

/// Point de passage unique des touches et de la molette : la palette d'abord, puis le lecteur quand il
/// couvre la fenêtre, puis la fiche ouverte, puis le parcours des cartes. Une saisie de texte ou une
/// boîte de dialogue gardent toujours leurs touches.
@MainActor
final class KeyRouter {
    static let shared = KeyRouter()
    private weak var state: AppState?
    weak var player: PlayerModel?
    private var monitors: [Any] = []

    func install(_ state: AppState) {
        guard monitors.isEmpty else { return }
        self.state = state
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.key(event) ?? true } ? event : nil
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.wheel(event) ?? true } ? event : nil
        }) { monitors.append(monitor) }
        // Boutons latéraux de la souris et balayage à trois doigts : page précédente, page suivante.
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown, .swipe], handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pointer(event) ?? true } ? event : nil
        }) { monitors.append(monitor) }
    }

    private var playerCovers: Bool {
        guard let state else { return false }
        return state.playing != nil && !state.playerMinimized
    }

    private func inMainWindow(_ event: NSEvent) -> Bool {
        guard let window = event.window, !(window is NSPanel) else { return false }
        return window.attachedSheet == nil && NSApp.modalWindow == nil
    }

    /// Touche envoyée par la télécommande : elle suit exactement le chemin d'une touche du clavier,
    /// même quand Lumio n'est pas au premier plan. Renvoie vrai si elle a été traitée.
    func remote(keyCode: UInt16) -> Bool {
        guard let window = FocusNav.mainWindow else { return false }
        // Une saisie restée en cours avalerait les flèches.
        if window.firstResponder is NSTextView { window.makeFirstResponder(nil) }
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: keyCode) else { return false }
        FocusNav.shared.remoteUntil = Date().addingTimeInterval(4)
        return !key(event)
    }

    /// Renvoie vrai si la touche n'a pas été traitée et doit suivre son chemin habituel.
    private func key(_ event: NSEvent) -> Bool {
        guard let state, inMainWindow(event) else { return true }
        let command = event.modifierFlags.contains(.command)
        let typing = event.window?.firstResponder is NSTextView

        if state.paletteOpen {
            switch event.keyCode {
            case 53: state.paletteOpen = false
            case 125: PaletteModel.shared.move(1)
            case 126: PaletteModel.shared.move(-1)
            case 36, 76: PaletteModel.shared.run()
            default:
                if command, event.charactersIgnoringModifiers?.lowercased() == "k" { state.paletteOpen = false; return false }
                return true
            }
            return false
        }

        if command {
            guard !playerCovers else { return true }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "k":
                state.openPalette()
                return false
            case "f":
                state.focusSearch()
                return false
            default: break
            }
            guard !typing else { return true }
            switch event.keyCode {
            case 123: state.goBack(); return false
            case 124: state.goForward(); return false
            default: return true
            }
        }

        // Le lecteur passe avant une saisie restée en cours dessous : le champ de recherche, masqué,
        // ne doit pas avaler Espace ou les flèches.
        if playerCovers {
            if typing { event.window?.makeFirstResponder(nil) }
            return player?.handle(key: event) ?? true
        }

        if typing {
            // Échap rend la main au reste de l'app sans effacer la saisie.
            if event.keyCode == 53 { event.window?.makeFirstResponder(nil); return false }
            // Flèche bas depuis le champ de recherche : on descend dans les cartes.
            if event.keyCode == 125, state.tab != .settings, !playerCovers,
               state.detail == nil, state.localSeries == nil, state.localMovie == nil, state.animeDetail == nil {
                event.window?.makeFirstResponder(nil)
                return !FocusNav.shared.move(.down)
            }
            return true
        }


        if state.remotePanelOpen {
            guard event.keyCode == 53 else { return true }
            state.remotePanelOpen = false
            return false
        }

        if state.detail != nil || state.localSeries != nil || state.localMovie != nil || state.animeDetail != nil {
            switch event.keyCode {
            case 53:
                state.detail = nil
                state.localSeries = nil
                state.localMovie = nil
                state.animeDetail = nil
                return false
            case 36, 76, 49:
                if let anime = state.animeDetail {
                    Task { await state.playAnimeResume(anime) }
                    return false
                }
                guard let video = state.detail else { return true }
                Task { await state.watch(video) }
                return false
            default: return true
            }
        }

        guard state.tab != .settings else { return true }
        let nav = FocusNav.shared
        switch event.keyCode {
        case 123: return !nav.move(.left)
        case 124: return !nav.move(.right)
        case 125: return !nav.move(.down)
        case 126: return !nav.move(.up)
        case 36, 76: return !nav.activate()
        case 49: return !nav.play()
        case 53:
            guard nav.hasFocus else { return true }
            nav.clear()
            return false
        default:
            if event.charactersIgnoringModifiers == "/" { state.focusSearch(); return false }
            return true
        }
    }

    /// Molette sur le lecteur : règle le volume. Ailleurs, elle fait défiler comme d'habitude.
    private func wheel(_ event: NSEvent) -> Bool {
        guard playerCovers, let player, inMainWindow(event), player.panel == nil, !player.isMini else { return true }
        // L'élan d'un geste au pavé tactile ne doit pas continuer à changer le volume.
        guard event.momentumPhase == [] else { return false }
        let delta = event.hasPreciseScrollingDeltas ? Float(event.scrollingDeltaY) * 0.004 : Float(event.scrollingDeltaY) * 0.05
        guard abs(delta) > 0.0005 else { return false }
        player.nudgeVolume(by: delta)
        return false
    }

    private func pointer(_ event: NSEvent) -> Bool {
        guard let state, inMainWindow(event), !playerCovers, !state.paletteOpen else { return true }
        if event.type == .swipe {
            if event.deltaX > 0 { state.goBack(); return false }
            if event.deltaX < 0 { state.goForward(); return false }
            return true
        }
        switch event.buttonNumber {
        case 3: state.goBack(); return false
        case 4: state.goForward(); return false
        default: return true
        }
    }
}

// MARK: - Message bref, avec annulation

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    var undo: (() -> Void)? = nil

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

extension AppState {
    func show(toast message: String, undo: (() -> Void)? = nil) {
        let toast = Toast(message: message, undo: undo)
        self.toast = toast
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in
            if self?.toast?.id == toast.id { self?.toast = nil }
        }
    }

    /// Ajoute ou retire une vidéo de « À regarder plus tard » ; le retrait s'annule.
    func toggleLater(_ video: VideoSummary) {
        if let index = watchLater.videos.firstIndex(where: { $0.id == video.id }) {
            watchLater.remove(video.id)
            show(toast: "Retirée de « À regarder plus tard »") { [weak self] in self?.watchLater.insert(video, at: index) }
        } else {
            watchLater.toggle(video)
        }
    }

    /// S'abonne à une chaîne ou s'en désabonne ; le désabonnement s'annule.
    func toggleFollow(id: String, name: String) {
        let wasFollowing = subscriptions.isFollowing(id)
        subscriptions.toggle(id: id, name: name)
        if wasFollowing {
            show(toast: "Désabonné de \(name)") { [weak self] in
                guard let self, !self.subscriptions.isFollowing(id) else { return }
                self.subscriptions.toggle(id: id, name: name)
            }
        }
    }

    /// Met un téléchargement à la corbeille ; l'annulation le remet à sa place.
    func deleteFromLibrary(_ item: LibraryItem) {
        guard let removed = library.remove(item) else { return }
        show(toast: "« \(item.title) » mis à la corbeille") { [weak self] in self?.library.restore(removed) }
    }

    func openPalette() {
        guard playing == nil || playerMinimized else { return }
        PaletteModel.shared.reset(self)
        paletteOpen = true
    }

    func focusSearch() {
        searchFocusRequest += 1
    }
}

struct ToastView: View {
    let toast: Toast
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 14) {
            Text(toast.message).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            if let undo = toast.undo {
                Button("Annuler") {
                    undo()
                    state.toast = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
        .background(Theme.surface2, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.6), radius: 16, y: 6)
    }
}

// MARK: - Squelettes de chargement

/// Bloc gris qui pulse doucement, à la place d'un contenu en cours de chargement.
struct SkeletonBlock: View {
    var radius: CGFloat = 6
    @EnvironmentObject var state: AppState
    @State private var bright = false

    /// Sous le lecteur, le bloc reste immobile : une animation perpétuelle derrière la vidéo fait
    /// redessiner l'app en continu et dégrade la cadence de l'image en plein écran.
    private var still: Bool { state.playing != nil && !state.playerMinimized }

    var body: some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(Color.white.opacity(bright ? 0.11 : 0.055))
            .task(id: still) {
                if still {
                    var stop = Transaction()
                    stop.disablesAnimations = true
                    withTransaction(stop) { bright = false }
                } else {
                    withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { bright = true }
                }
            }
    }
}

struct SkeletonCard: View {
    var width: CGFloat? = 264

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            SkeletonBlock().aspectRatio(16 / 9, contentMode: .fit)
            VStack(alignment: .leading, spacing: 6) {
                SkeletonBlock(radius: 3).frame(height: 11)
                SkeletonBlock(radius: 3).frame(width: 110, height: 9)
            }
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
        }
        .frame(width: width)
    }
}

/// Rangée fantôme, de la forme d'une rangée de vidéos.
struct SkeletonShelf: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SkeletonBlock(radius: 4).frame(width: 220, height: 17)
            HStack(alignment: .top, spacing: 12) {
                ForEach(0..<6, id: \.self) { _ in SkeletonCard() }
            }
        }
        .padding(.horizontal, 48)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Grille fantôme, de la forme d'une page de résultats.
struct SkeletonGrid: View {
    var count = 12

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 320), spacing: 14)], alignment: .leading, spacing: 26) {
            ForEach(0..<count, id: \.self) { _ in SkeletonCard(width: nil) }
        }
        .allowsHitTesting(false)
    }
}
