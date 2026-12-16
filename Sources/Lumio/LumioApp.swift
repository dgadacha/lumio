import SwiftUI

@main
struct LumioApp: App {
    @StateObject private var state = AppState()
    @AppStorage("sidebarCollapsed") private var sidebarCollapsed = false
    @AppStorage(TVMode.key) private var tvMode = false

    var body: some Scene {
        Window("Lumio", id: "main") {
            RootView()
                .environmentObject(state)
                .environmentObject(state.library)
                .environmentObject(state.downloads)
                .environmentObject(state.history)
                .environmentObject(state.local)
                .environmentObject(state.watchLater)
                .environmentObject(state.queue)
                .environmentObject(state.subscriptions)
                .environmentObject(state.artwork)
                .frame(minWidth: 1080, minHeight: 680)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1380, height: 880)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu(L("Navigation")) {
                Button(L("Page précédente")) { state.goBack() }.keyboardShortcut("[", modifiers: .command)
                Button(L("Page suivante")) { state.goForward() }.keyboardShortcut("]", modifiers: .command)
                Button(sidebarCollapsed ? L("Déplier le menu latéral") : L("Plier le menu latéral")) {
                    withAnimation(.easeOut(duration: 0.2)) { sidebarCollapsed.toggle() }
                }
                .keyboardShortcut("s", modifiers: [.command, .control])
                Button(tvMode ? L("Quitter le mode TV") : L("Passer en mode TV")) { TVMode.toggle() }
                    .keyboardShortcut("t", modifiers: [.command, .control])
                Divider()
                // ⌘K, ⌘F et ⌘← / ⌘→ sont traités par le routeur de touches : ces lignes les rappellent.
                Button(L("Aller à… (⌘K)")) { state.openPalette() }
                Button(L("Rechercher (⌘F)")) { state.focusSearch() }
            }
        }
    }
}

/// Mode TV : l'interface est faite pour être lue depuis un canapé. Elle est mise en page dans une
/// fenêtre fictive d'environ 1280 points de large, puis grossie pour remplir la vraie : sur un
/// téléviseur, tout (textes, cartes, boutons) grandit dans la même proportion, quelle que soit sa
/// définition. Hors mode TV, le facteur vaut 1 et rien ne change.
struct InterfaceScale: ViewModifier {
    @AppStorage(TVMode.key) private var tvMode = false

    /// Largeur de la fenêtre fictive du mode TV.
    static let tvWidth: CGFloat = 1280
    /// La fenêtre fictive ne descend jamais sous la taille minimale de l'app.
    static let minimum = CGSize(width: 1080, height: 680)

    static func scale(tv: Bool, in size: CGSize) -> CGFloat {
        guard tv else { return 1 }
        return max(1, min(size.width / tvWidth, size.width / minimum.width, size.height / minimum.height))
    }

    /// Vrai pour le contenu qui tenait compte de la barre de titre (fiches, palette) : la marge
    /// du haut lui est rendue, pour qu'il reste exactement où il était.
    var keepsTitleBarInset = false

    func body(content: Content) -> some View {
        // Le premier lecteur de géométrie reste dans la zone sûre et ne sert qu'à connaître la
        // hauteur de la barre de titre ; le second occupe toute la fenêtre.
        GeometryReader { safe in
            let inset = keepsTitleBarInset ? safe.safeAreaInsets.top : 0
            GeometryReader { geo in
                let scale = Self.scale(tv: tvMode, in: geo.size)
                content
                    .safeAreaPadding(.top, inset / scale)
                    .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .ignoresSafeArea()
        }
    }
}

/// Bascule du mode TV. L'activer passe la fenêtre en plein écran ; le quitter l'en sort, si c'est le
/// mode TV qui l'y avait mise.
@MainActor
enum TVMode {
    static let key = "tvMode"
    private static var enteredFullScreen = false

    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    static func toggle() {
        let on = !isOn
        UserDefaults.standard.set(on, forKey: key)
        guard let window = FocusNav.mainWindow else { return }
        let fullScreen = window.styleMask.contains(.fullScreen)
        if on, !fullScreen {
            enteredFullScreen = true
            window.toggleFullScreen(nil)
        } else if !on, fullScreen, enteredFullScreen {
            window.toggleFullScreen(nil)
        }
        if !on { enteredFullScreen = false }
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState

    /// Le lecteur occupe toute la fenêtre (il est ouvert, et pas en mode réduit).
    private var playerCovers: Bool { state.playing != nil && !state.playerMinimized }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()

            // Tout ce qui se parcourt (menu, pages, fiches, palette) passe par l'échelle du mode TV.
            // Le lecteur reste en dehors : sa surface vidéo ne doit subir aucune transformation.
            ZStack(alignment: .top) {
                // Sous le lecteur, le menu et la barre du haut sont rendus invisibles : laissé tel quel, le
                // champ de recherche (une vue AppKit) empêche macOS de rafraîchir la vidéo à sa cadence en
                // plein écran, et l'image se fige par à-coups. Ils restent en place, donc leur état est conservé.
                HStack(spacing: 0) {
                    Sidebar()
                        .opacity(playerCovers ? 0 : 1)
                        .allowsHitTesting(!playerCovers)

                    ZStack(alignment: .top) {
                        Group {
                            switch state.tab {
                            case .home: HomeView()
                            case .subscriptions: SubscriptionsView()
                            case .categories:
                                if let category = state.category {
                                    CategoryView(category: category).id(category.id)
                                } else {
                                    CategoriesView()
                                }
                            case .local: LocalLibraryView()
                            case .search: SearchView()
                            case .library: LibraryView()
                            case .downloads: DownloadsView()
                            case .settings: SettingsView()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                        TopBar()
                            .opacity(playerCovers ? 0 : 1)
                            .allowsHitTesting(!playerCovers)
                    }
                    .clipped()
                }
                .ignoresSafeArea()

                // La palette n'existe que le temps de son usage : son champ de saisie ne reste jamais
                // sous le lecteur.
                if state.paletteOpen, !playerCovers {
                    PaletteView()
                        .environment(\.focusLayer, -1)
                        .transition(.opacity)
                        .zIndex(4)
                }

                if state.queueOpen, !playerCovers {
                    QueuePanel()
                        .environment(\.focusLayer, 1)
                        .transition(.opacity)
                        .zIndex(2)
                }

                if state.remotePanelOpen, !playerCovers {
                    RemotePanel()
                        .environment(\.focusLayer, -1)
                        .transition(.opacity)
                        .zIndex(5)
                }

                if let item = state.localSeries.map(LocalItem.series) ?? state.localMovie.map(LocalItem.movie) {
                    LocalDetailOverlay(item: item)
                        .id(item.id)
                        .environment(\.focusLayer, 1)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        .zIndex(2)
                }

                if let video = state.detail {
                    DetailOverlay(video: video)
                        .id(video.id)
                        .environment(\.focusLayer, 1)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        .zIndex(2)
                }
            }
            .modifier(InterfaceScale(keepsTitleBarInset: true))

            if let media = state.playing {
                PlayerView(media: media)
                    .id(media.id)
                    .environment(\.focusLayer, -1)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(3)
                    // En mode réduit, le lecteur reste en place (son calque alimente la fenêtre flottante)
                    // mais ne masque plus l'app et ne capte plus les clics.
                    .opacity(state.playerMinimized ? 0 : 1)
                    .allowsHitTesting(!state.playerMinimized)
            }
        }
        .overlay {
            // Les messages du bas de l'écran suivent eux aussi l'échelle du mode TV.
            ZStack(alignment: .bottom) {
                Color.clear.allowsHitTesting(false)
                // Préparation d'un fichier local : visible et annulable, même si elle ne dure qu'un instant.
                if state.localPreparing != nil, state.playing == nil {
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text(L("Préparation de la lecture…")).font(.system(size: 13, weight: .semibold))
                        Button(L("Annuler")) { state.cancelLocalPreparation() }
                            .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.18), text: .white))
                    }
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Theme.surface2, in: Capsule())
                    .shadow(color: .black.opacity(0.6), radius: 16, y: 6)
                    .padding(.bottom, 28)
                    .transition(.opacity)
                } else if let toast = state.toast, !playerCovers {
                    ToastView(toast: toast)
                        .id(toast.id)
                        .padding(.bottom, 28)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .modifier(InterfaceScale())
            .environment(\.focusLayer, -1)
        }
        .animation(.easeOut(duration: 0.2), value: state.toast)
        .animation(.easeOut(duration: 0.14), value: state.paletteOpen)
        .animation(.easeOut(duration: 0.16), value: state.remotePanelOpen)
        .animation(.easeOut(duration: 0.16), value: state.queueOpen)
        .onAppear {
            // Au lancement, le champ de recherche ne doit pas capter le clavier : les flèches, Espace
            // et Entrée servent d'abord à parcourir les cartes.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { FocusNav.mainWindow?.makeFirstResponder(nil) }
        }
        .animation(.easeOut(duration: 0.22), value: state.detail)
        .animation(.easeOut(duration: 0.22), value: state.localSeries)
        .animation(.easeOut(duration: 0.22), value: state.localMovie)
        .animation(.easeOut(duration: 0.25), value: state.playing)
        .alert(L("Lecture impossible"), isPresented: Binding(get: { state.streamError != nil }, set: { if !$0 { state.streamError = nil } })) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(state.streamError ?? "")
        }
    }
}

// MARK: - Logo

/// Logo typographique de l'app, lu dans le bundle. Sans bundle (lancement par `swift run`),
/// on retombe sur le nom en texte.
struct Wordmark: View {
    var height: CGFloat = 20
    private static let image: NSImage? = Bundle.main.url(forResource: "Wordmark", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }

    var body: some View {
        if let image = Self.image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(height: height)
                .fixedSize()
                .accessibilityLabel("Lumio")
        } else {
            Text("LUMIO")
                .font(.system(size: 23, weight: .black, design: .rounded))
                .kerning(2.5)
                .foregroundStyle(Theme.accent)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

// MARK: - Barre du haut

struct TopBar: View {
    @EnvironmentObject var state: AppState
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 18) {
            HStack(spacing: 2) {
                historyButton("chevron.left", enabled: state.canGoBack, help: L("Page précédente (⌘←)")) { state.goBack() }
                historyButton("chevron.right", enabled: state.canGoForward, help: L("Page suivante (⌘→)")) { state.goForward() }
            }
            .padding(.leading, 20)

            Spacer()

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.dim)
                TextField(L("Titres, chaînes ou lien YouTube"), text: $state.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searchFocused)
                    .onSubmit { state.runSearch() }
                    .onChange(of: state.searchFocusRequest) { searchFocused = true }
                if state.aiEnabled, !state.query.isEmpty, !state.query.hasPrefix("http") {
                    Button { state.runSmartSearch() } label: {
                        Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .help(L("Demander à Claude : écrivez ce que vous cherchez en langage courant"))
                }
                if !state.query.isEmpty {
                    Button { state.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.faint)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(minWidth: 150, maxWidth: searchFocused || !state.query.isEmpty ? 420 : 320)
            .frame(height: 32)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(searchFocused ? 0.7 : 0.22)))
            .animation(.easeOut(duration: 0.2), value: searchFocused)

            Button { state.openPalette() } label: {
                Text("⌘K")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.dim)
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.22)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Aller à une page, une chaîne, une vidéo…"))
            .padding(.trailing, 32)
        }
        .frame(height: 62)
        .background(
            LinearGradient(colors: [.black.opacity(0.92), .black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 96)
                .frame(maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
        )
        .ignoresSafeArea()
    }

    private func historyButton(_ symbol: String, enabled: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.22))
                .frame(width: 24, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(help)
    }
}
