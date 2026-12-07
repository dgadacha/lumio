import SwiftUI

/// Rubriques de la page Réglages : une seule est affichée à la fois.
enum SettingsSection: String, CaseIterable, Identifiable {
    case playback, home, films, downloads, storage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .playback: "Lecture"
        case .home: "Accueil"
        case .films: "Films et séries"
        case .downloads: "Téléchargements"
        case .storage: "Stockage"
        }
    }

    var icon: String {
        switch self {
        case .playback: "play.fill"
        case .home: "house.fill"
        case .films: "film.fill"
        case .downloads: "arrow.down.circle.fill"
        case .storage: "internaldrive.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .playback: "Enchaînement des vidéos, aperçus, affichage sur un téléviseur et télécommande."
        case .home: "Ce que l'accueil met en avant, et les suggestions rédigées par Claude."
        case .films: "Les dossiers de votre disque, leurs affiches et leurs résumés."
        case .downloads: "Où vont les vidéos, dans quelle qualité, et le moteur qui les récupère."
        case .storage: "La place occupée par Lumio sur ce Mac, et de quoi en libérer."
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var history: WatchHistory
    @EnvironmentObject var local: LocalLibrary
    @EnvironmentObject var artwork: ArtworkLibrary
    @State private var tmdbDraft = ""
    @State private var tmdbSaved = TMDBKeyStore.hasKey
    @AppStorage("settingsSection") private var sectionName = SettingsSection.playback.rawValue
    @AppStorage("downloadDir") private var downloadDir = ""
    @AppStorage("defaultHeight") private var defaultHeight = 1080
    @AppStorage("autoplayNext") private var autoplayNext = true
    @AppStorage("hoverPreview") private var hoverPreview = true
    @AppStorage("skipSponsors") private var skipSponsors = true
    @AppStorage("skipIntros") private var skipIntros = true
    @AppStorage(TVMode.key) private var tvMode = false
    @AppStorage(RemoteControl.enabledKey) private var remoteEnabled = false
    @State private var rowsText = ""
    @State private var keyDraft = ""
    @State private var keySaved = APIKeyStore.hasKey
    @State private var keyMessage = ""

    private var section: SettingsSection { SettingsSection(rawValue: sectionName) ?? .playback }

    var body: some View {
        PageScaffold(title: "Réglages", subtitle: section.subtitle) {
            HStack(spacing: 8) {
                ForEach(SettingsSection.allCases) { item in
                    SettingsTab(section: item, selected: item == section) { sectionName = item.rawValue }
                }
            }
            .padding(.top, 4)

            VStack(alignment: .leading, spacing: 26) {
                switch section {
                case .playback: playback
                case .home: home
                case .films: films
                case .downloads: downloads
                case .storage: storage
                }
            }
            .frame(maxWidth: 820, alignment: .leading)
            .buttonStyle(SettingsButtonStyle())
            .toggleStyle(SettingsSwitchStyle())
        }
        .onAppear { rowsText = state.rowsConfig }
    }

    // MARK: Lecture

    @ViewBuilder private var playback: some View {
        SettingsGroup("Enchaînement") {
            SettingRow(icon: "forward.end.fill", title: "Lecture automatique de la suite",
                       detail: "À la fin d'un épisode ou d'une vidéo, la suite démarre après un compte à rebours de quelques secondes, annulable.") {
                Toggle("", isOn: $autoplayNext)
            }
            RowDivider()
            SettingRow(icon: "cursorarrow.rays", title: "Aperçu vidéo au survol des cartes",
                       detail: "Après un court survol, la vidéo joue quelques secondes dans la vignette, sans le son. Chaque aperçu demande le flux à YouTube : désactivez-le sur une connexion lente ou limitée.") {
                Toggle("", isOn: $hoverPreview)
            }
        }
        SettingsGroup("Passages sautés") {
            SettingRow(icon: "forward.fill", title: "Sauter les sponsors",
                       detail: "Les passages sponsorisés, l'autopromotion et les rappels d'abonnement des vidéos YouTube sont passés d'office, avec un bouton pour y revenir. Ils sont signalés par la communauté SponsorBlock, qui ne peut pas savoir quelle vidéo vous regardez.") {
                Toggle("", isOn: $skipSponsors)
            }
            RowDivider()
            SettingRow(icon: "film", title: "Sauter aussi les intros et génériques de fin",
                       detail: "S'applique à la prochaine vidéo lancée.") {
                Toggle("", isOn: $skipIntros).disabled(!skipSponsors)
            }
        }
        SettingsGroup("Depuis le canapé") {
            SettingRow(icon: "tv.fill", title: "Mode TV",
                       detail: "Agrandit toute l'interface et passe la fenêtre en plein écran. Les flèches, Entrée et Échap suffisent pour tout parcourir. Raccourci : ⌃⌘T.") {
                Toggle("", isOn: Binding(get: { tvMode }, set: { if $0 != tvMode { TVMode.toggle() } }))
            }
            RowDivider()
            SettingRow(icon: "iphone.radiowaves.left.and.right", title: "Télécommande sur le téléphone",
                       detail: remoteEnabled ? "Un téléphone du même réseau peut piloter Lumio après avoir scanné le QR code."
                           : "Une fois activée, un QR code relie votre téléphone, sans rien installer.") {
                StatusPill(text: remoteEnabled ? "Activée" : "Éteinte", on: remoteEnabled)
                Button(remoteEnabled ? "Afficher le QR code" : "Configurer") { state.remotePanelOpen = true }
            }
        }
    }

    // MARK: Accueil

    @ViewBuilder private var home: some View {
        SettingsGroup("Suggestions par Claude",
                      footer: "Désactivé par défaut. Une fois activé, les titres et chaînes de votre bibliothèque et de votre historique de lecture, votre avancement, vos recherches récentes et, pour les chaînes à découvrir et le rangement des abonnements, les noms des chaînes que vous suivez et les titres de leurs vidéos récentes sont envoyés, ainsi que, quand vous les utilisez, la phrase d'une recherche confiée à Claude et les sous-titres d'une vidéo dont vous ouvrez le panneau « Demander à la vidéo ». Tout cela est envoyé à l'API d'Anthropic (modèle \(ClaudeClient.model)), facturée sur votre clé. Lumio ne rappelle l'API que si votre historique change, au plus une fois par heure. Clé à créer sur console.anthropic.com.") {
            SettingRow(icon: "sparkles", title: "Rangées « Pour vous » sur l'accueil",
                       detail: "Claude propose trois rangées d'après votre bibliothèque et vos recherches.") {
                Toggle("", isOn: $state.aiEnabled)
            }
            RowDivider()
            SettingRow(icon: "key.fill", title: "Clé API Anthropic",
                       detail: keySaved ? "Enregistrée dans le Trousseau de ce Mac." : "Aucune clé enregistrée.") {
                StatusPill(text: keySaved ? "Enregistrée" : "Absente", on: keySaved)
            }
            SettingBlock {
                HStack(spacing: 8) {
                    SecureField(keySaved ? "Remplacer la clé…" : "sk-ant-…", text: $keyDraft)
                        .settingsField()
                    Button("Enregistrer") {
                        let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        keySaved = APIKeyStore.save(key)
                        keyMessage = keySaved ? "Clé enregistrée dans le Trousseau." : "Impossible d'écrire dans le Trousseau."
                        keyDraft = ""
                        if keySaved { Task { await state.refreshSuggestions(force: true) } }
                    }
                    .buttonStyle(SettingsButtonStyle(kind: .prominent))
                    .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if keySaved {
                        Button("Supprimer") {
                            APIKeyStore.delete()
                            state.clearSuggestions()
                            keySaved = APIKeyStore.hasKey
                            keyMessage = "Clé supprimée."
                        }
                        .buttonStyle(SettingsButtonStyle(kind: .destructive))
                    }
                }
            }
            RowDivider()
            SettingRow(icon: "arrow.clockwise", title: "Actualiser les suggestions",
                       detail: state.aiBusy ? "Claude réfléchit…" : (state.aiError ?? (keyMessage.isEmpty ? "Demande de nouvelles rangées tout de suite." : keyMessage))) {
                if state.aiBusy { ProgressView().controlSize(.small) }
                Button("Actualiser") { Task { await state.refreshSuggestions(force: true) } }
                    .disabled(!state.aiEnabled || !keySaved || state.aiBusy)
            }
        }

        SettingsGroup("Rangées de l'accueil") {
            SettingBlock {
                Text("Une rangée par ligne : Titre | recherche (ou lien de playlist ou de chaîne).")
                    .font(.system(size: 12)).foregroundStyle(Theme.dim)
                TextEditor(text: $rowsText)
                    .font(.system(size: 12.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(height: 170)
                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08)))
                HStack(spacing: 8) {
                    Button("Enregistrer et recharger") {
                        UserDefaults.standard.set(rowsText, forKey: "homeRows")
                        state.tab = .home
                        Task { await state.loadHome(force: true) }
                    }
                    .buttonStyle(SettingsButtonStyle(kind: .prominent))
                    Button("Rétablir par défaut") { rowsText = AppState.defaultRows }
                }
            }
        }
    }

    // MARK: Films et séries

    @ViewBuilder private var films: some View {
        SettingsGroup("Dossiers analysés",
                      footer: "Lumio ne fait que lire : vos fichiers ne sont ni déplacés, ni renommés, ni supprimés.") {
            ForEach(local.folders, id: \.self) { folder in
                HStack(spacing: 14) {
                    IconTile(symbol: "folder.fill")
                    Text(folder).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 12)
                    Button { local.folders.removeAll { $0 == folder } } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 15))
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.faint)
                    .keyFocusable(radius: 9) { local.folders.removeAll { $0 == folder } }
                    .help("Ne plus analyser ce dossier")
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                RowDivider()
            }
            SettingBlock {
                HStack(spacing: 8) {
                    Button("Ajouter un dossier…") { addScanFolder() }
                    Button("Rétablir par défaut") { local.folders = LocalLibrary.defaultFolders }
                    Spacer()
                    if local.scanning { ProgressView().controlSize(.small) }
                    Button("Analyser maintenant") { Task { await local.scan() } }
                        .buttonStyle(SettingsButtonStyle(kind: .prominent))
                        .disabled(local.scanning)
                }
            }
        }

        SettingsGroup("Affiches et résumés d'épisodes (TMDB)",
                      footer: "Clé gratuite à créer sur themoviedb.org (Paramètres → API). Seuls le titre et l'année de chaque œuvre sont envoyés à TMDB. Une affiche n'est retenue que si le titre correspond exactement et que l'année concorde ; sinon la vignette tirée du fichier est conservée.\nThis product uses the TMDB API but is not endorsed or certified by TMDB.") {
            SettingRow(icon: "photo.on.rectangle.angled", title: "Affiches, images de fond et résumés d'épisodes",
                       detail: artwork.loading ? "Recherche des affiches…"
                           : (artwork.error ?? "\(artwork.items.values.filter(\.found).count) œuvre(s) reconnue(s) sur \(artwork.items.count) cherchée(s)")) {
                Toggle("", isOn: $artwork.enabled)
            }
            RowDivider()
            SettingRow(icon: "key.fill", title: "Clé TMDB",
                       detail: tmdbSaved ? "Enregistrée dans le Trousseau de ce Mac." : "Aucune clé enregistrée.") {
                StatusPill(text: tmdbSaved ? "Enregistrée" : "Absente", on: tmdbSaved)
            }
            SettingBlock {
                HStack(spacing: 8) {
                    SecureField(tmdbSaved ? "Remplacer la clé…" : "Clé API ou jeton d'accès TMDB", text: $tmdbDraft)
                        .settingsField()
                    Button("Enregistrer") {
                        tmdbSaved = TMDBKeyStore.save(tmdbDraft.trimmingCharacters(in: .whitespacesAndNewlines))
                        tmdbDraft = ""
                        if tmdbSaved { Task { await state.refreshArtwork(force: true) } }
                    }
                    .buttonStyle(SettingsButtonStyle(kind: .prominent))
                    .disabled(tmdbDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if tmdbSaved {
                        Button("Supprimer") {
                            TMDBKeyStore.delete()
                            tmdbSaved = TMDBKeyStore.hasKey
                        }
                        .buttonStyle(SettingsButtonStyle(kind: .destructive))
                    }
                }
            }
            RowDivider()
            SettingBlock {
                HStack(spacing: 8) {
                    Button("Chercher à nouveau") { Task { await state.refreshArtwork(force: true) } }
                        .disabled(!tmdbSaved || artwork.loading)
                    Button(artwork.missingOverviews > 0 ? "Récupérer les descriptions (\(artwork.missingOverviews))"
                           : "Descriptions à jour") { Task { await artwork.fetchOverviews() } }
                        .disabled(!tmdbSaved || artwork.loading || artwork.missingOverviews == 0)
                    Spacer()
                    Button("Effacer les affiches et vos choix") { artwork.clear() }
                        .buttonStyle(SettingsButtonStyle(kind: .destructive))
                        .disabled(artwork.items.isEmpty)
                        .help("Efface les affiches trouvées, ainsi que les œuvres que vous avez choisies à la main.")
                }
            }
        }

        SettingsGroup("Descriptions rédigées par Claude",
                      footer: "Utilise votre clé API Claude (rubrique Accueil). Seuls le titre, l'année et le type (film ou série) de chaque œuvre sont envoyés à l'API d'Anthropic, jamais les noms de fichiers ni les chemins. Les résumés sont écrits de mémoire par le modèle et peuvent contenir des erreurs.") {
            SettingRow(icon: "text.quote", title: "Fiches des films et séries",
                       detail: local.describing ? "Claude rédige les fiches…"
                           : (local.describeError ?? "\(local.info.values.filter(\.known).count) fiche(s) en cache · chaque titre n'est demandé qu'une fois")) {
                Toggle("", isOn: $local.describeEnabled)
            }
            RowDivider()
            SettingRow(icon: "trash.fill", title: "Fiches en cache", detail: "Elles seront redemandées à la prochaine analyse.") {
                Button("Effacer") { local.clearInfo() }
                    .buttonStyle(SettingsButtonStyle(kind: .destructive))
                    .disabled(local.info.isEmpty)
            }
        }
    }

    // MARK: Téléchargements

    @ViewBuilder private var downloads: some View {
        SettingsGroup("Destination") {
            SettingRow(icon: "folder.fill", title: "Dossier de destination", detail: Paths.downloads.path) {
                Button("Choisir…") { chooseFolder() }
                Button("Ouvrir") {
                    try? FileManager.default.createDirectory(at: Paths.downloads, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(Paths.downloads)
                }
            }
            RowDivider()
            SettingRow(icon: "4k.tv.fill", title: "Résolution proposée par défaut",
                       detail: "Celle qui est présélectionnée sur la fiche d'une vidéo.") { EmptyView() }
            HStack(spacing: 8) {
                ForEach([2160, 1440, 1080, 720, 480], id: \.self) { height in
                    Chip(label: "\(height)p", detail: VideoDetail.heightTag(height), selected: defaultHeight == height) {
                        defaultHeight = height
                    }
                }
                Spacer()
            }
            .buttonStyle(.plain)
            .padding(.leading, 60).padding(.trailing, 16).padding(.bottom, 14)
        }

        SettingsGroup("Moteur de téléchargement",
                      footer: "Une fois par jour, quand aucun téléchargement n'est en cours, Lumio vérifie et installe la dernière version de yt-dlp dans son dossier de données, sans toucher au reste du système. ffmpeg doit être présent (Homebrew).") {
            SettingRow(icon: "shippingbox.fill", title: state.engine.version.map { "yt-dlp \($0)" } ?? "Non installé",
                       detail: state.engineLog.isEmpty
                           ? (state.engine.managed ? "Copie privée gérée par Lumio" : (state.engine.path ?? "Aucun moteur trouvé"))
                           : state.engineLog, detailLines: 1) {
                if state.engineBusy { ProgressView().controlSize(.small) }
                Button(state.engine.managed ? "Mettre à jour" : "Installer la dernière version") { state.updateEngine() }
                    .disabled(state.engineBusy)
            }
            RowDivider()
            SettingRow(icon: "clock.arrow.circlepath", title: "Mise à jour automatique",
                       detail: state.engineLastCheck.map { "Dernière vérification : \($0.formatted(date: .abbreviated, time: .shortened))" }
                           ?? "Aucune vérification pour l'instant") {
                Toggle("", isOn: $state.engineAutoUpdate)
            }
        }
    }

    // MARK: Stockage

    @ViewBuilder private var storage: some View {
        StoragePanel()
        SettingsGroup("Historique de lecture") {
            SettingRow(icon: "clock.fill",
                       title: state.history.entries.isEmpty ? "Aucune vidéo regardée en streaming"
                           : "\(state.history.entries.count) vidéo(s) regardée(s) en streaming",
                       detail: "Sert à reprendre la lecture là où vous vous êtes arrêté. Reste sur ce Mac.") {
                Button("Effacer l'historique") { state.history.clear() }
                    .buttonStyle(SettingsButtonStyle(kind: .destructive))
                    .disabled(state.history.entries.isEmpty)
            }
        }
    }

    private func addScanFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Ajouter"
        if panel.runModal() == .OK {
            for url in panel.urls where !local.folders.contains(url.path) { local.folders.append(url.path) }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = Paths.downloads
        if panel.runModal() == .OK, let url = panel.url {
            downloadDir = url.path
        }
    }
}

// MARK: - Briques de la page

/// Onglet d'une rubrique, dans le style des pastilles de l'app.
private struct SettingsTab: View {
    let section: SettingsSection
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: section.icon).font(.system(size: 12, weight: .semibold))
                Text(section.title).font(.system(size: 13.5, weight: .semibold))
            }
            .padding(.horizontal, 15).padding(.vertical, 9)
            .foregroundStyle(selected ? Color.black : Color.white.opacity(hover ? 1 : 0.8))
            .background(selected ? Color.white : Color.white.opacity(hover ? 0.14 : 0.08), in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(selected ? 0 : 0.12)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: selected)
        .keyFocusable(radius: 17, activate: action)
    }
}

/// Bloc de réglages : un intitulé discret, un panneau, une note éventuelle dessous.
struct SettingsGroup<Content: View>: View {
    let title: String
    var footer: String = ""
    @ViewBuilder var content: Content

    init(_ title: String, footer: String = "", @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold)).tracking(1.5)
                .foregroundStyle(Theme.faint)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.06)))
            if !footer.isEmpty {
                Text(footer)
                    .font(.system(size: 11.5)).foregroundStyle(Theme.faint)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// Une ligne : pictogramme, titre, explication, et la commande à droite.
struct SettingRow<Trailing: View>: View {
    let icon: String
    let title: String
    var detail: String = ""
    var detailLines: Int? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            IconTile(symbol: icon)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12)).foregroundStyle(Theme.dim)
                        .lineLimit(detailLines).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            HStack(spacing: 8) { trailing }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
    }
}

/// Contenu libre dans un bloc, aligné sur le texte des lignes.
struct SettingBlock<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 13)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1).padding(.leading, 60)
    }
}

struct IconTile: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.85))
            .frame(width: 30, height: 30)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// État en un mot : point de couleur et libellé.
struct StatusPill: View {
    let text: String
    let on: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(on ? Color.green : Color.white.opacity(0.3)).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(on ? Color.white : Theme.dim)
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Color.white.opacity(0.06), in: Capsule())
    }
}

/// Interrupteur aux couleurs de l'app.
struct SettingsSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? Theme.accent : Color.white.opacity(0.16))
                .frame(width: 42, height: 25)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 19, height: 19).padding(3)
                        .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
                }
                .animation(.easeOut(duration: 0.16), value: configuration.isOn)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
        .keyFocusable(radius: 12) { configuration.isOn.toggle() }
    }
}

/// Bouton des réglages : discret par défaut, plein pour l'action principale, rouge pour ce qui efface.
struct SettingsButtonStyle: PrimitiveButtonStyle {
    enum Kind { case normal, prominent, destructive }
    var kind: Kind = .normal

    func makeBody(configuration: Configuration) -> some View {
        FocusableButton(radius: 7, trigger: configuration.trigger) { configuration.label }
            .buttonStyle(FaceStyle(kind: kind))
    }

    private struct FaceStyle: ButtonStyle {
        let kind: Kind
        func makeBody(configuration: Configuration) -> some View { Face(kind: kind, configuration: configuration) }
    }

    private struct Face: View {
        let kind: Kind
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false

        private var text: Color {
            switch kind {
            case .normal: .white
            case .prominent: .black
            case .destructive: Color(red: 1, green: 0.42, blue: 0.38)
            }
        }

        private var fill: Color {
            switch kind {
            case .normal: Color.white.opacity(hover ? 0.18 : 0.11)
            case .prominent: Color.white.opacity(hover ? 0.9 : 1)
            case .destructive: Color.red.opacity(hover ? 0.24 : 0.14)
            }
        }

        var body: some View {
            configuration.label
                .font(.system(size: 12.5, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(text)
                .padding(.horizontal, 13).padding(.vertical, 7)
                .background(fill, in: RoundedRectangle(cornerRadius: 7))
                .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .onHover { hover = $0 }
        }
    }
}

extension View {
    /// Champ de saisie sombre, sans le cadre du système.
    func settingsField() -> some View {
        textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.1)))
    }
}


// MARK: - Espace disque

/// Ce que Lumio occupe sur le disque, et de quoi en libérer.
/// Seuls les téléchargements de Lumio et son cache peuvent être supprimés d'ici ;
/// les films et séries de l'utilisateur sont en lecture seule.
struct StoragePanel: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var library: Library
    @EnvironmentObject var local: LocalLibrary
    @State private var cacheSize: Int64 = 0
    @State private var confirmWatched = false
    @State private var pendingDelete: LibraryItem?

    private var watched: [LibraryItem] { library.watchedItems }
    private var watchedSize: Int64 { watched.reduce(0) { $0 + $1.size } }
    private var localSize: Int64 {
        local.catalog.series.reduce(0) { $0 + $1.totalSize } + local.catalog.movies.reduce(0) { $0 + $1.size }
    }

    private var parts: [(name: String, size: Int64, color: Color)] {
        [("Téléchargements de Lumio", library.totalSize, Theme.accent),
         ("Films et séries du disque", localSize, Color.white.opacity(0.55)),
         ("Cache", cacheSize, Color.white.opacity(0.25))]
    }

    var body: some View {
        let total = parts.reduce(Int64(0)) { $0 + $1.size }
        SettingsGroup("Répartition") {
            SettingBlock {
                HStack(alignment: .firstTextBaseline) {
                    Text(total > 0 ? Fmt.bytes(total) : "Rien pour l'instant").font(.system(size: 24, weight: .heavy))
                    Text("au total").font(.system(size: 12.5)).foregroundStyle(Theme.dim)
                }
                GeometryReader { proxy in
                    HStack(spacing: 2) {
                        ForEach(parts, id: \.name) { part in
                            if part.size > 0, total > 0 {
                                Rectangle().fill(part.color)
                                    .frame(width: max(3, (proxy.size.width - 4) * CGFloat(part.size) / CGFloat(total)))
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: 10)
                .background(Color.white.opacity(0.07))
                .clipShape(Capsule())
                HStack(spacing: 20) {
                    ForEach(parts, id: \.name) { part in
                        HStack(spacing: 7) {
                            Circle().fill(part.color).frame(width: 8, height: 8)
                            Text(part.name).font(.system(size: 12)).foregroundStyle(Theme.dim)
                            Text(part.size > 0 ? Fmt.bytes(part.size) : "Vide").font(.system(size: 12, weight: .semibold).monospacedDigit())
                        }
                    }
                }
            }
        }

        SettingsGroup("Téléchargements de Lumio",
                      footer: library.items.isEmpty ? ""
                          : "Une vidéo compte comme vue une fois regardée jusqu'au bout. Les suppressions vont dans la corbeille.") {
            if library.items.isEmpty {
                SettingRow(icon: "arrow.down.circle.fill", title: "Aucune vidéo téléchargée") { EmptyView() }
            } else {
                ForEach(library.items.sorted { $0.size > $1.size }.prefix(6)) { item in
                    HStack(spacing: 12) {
                        Text(Fmt.bytes(item.size))
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .frame(width: 74, alignment: .trailing)
                        Text(item.title).font(.system(size: 13)).lineLimit(1)
                        if item.watched == true {
                            Label("Vue", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
                        }
                        Spacer()
                        Button { pendingDelete = item } label: { Image(systemName: "trash") }
                            .buttonStyle(.plain).foregroundStyle(Theme.dim)
                            .keyFocusable(radius: 6) { pendingDelete = item }
                            .help("Mettre à la corbeille")
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1).padding(.leading, 16)
                }
                SettingBlock {
                    HStack {
                        Text(library.items.count > 6 ? "Les 6 plus lourdes sur \(library.items.count)" : "\(library.items.count) vidéo(s)")
                            .font(.system(size: 12)).foregroundStyle(Theme.dim)
                        Spacer()
                        Button(watched.isEmpty ? "Aucune vidéo vue à supprimer"
                               : "Mettre à la corbeille les \(watched.count) vidéo(s) vue(s) · \(Fmt.bytes(watchedSize))") {
                            confirmWatched = true
                        }
                        .buttonStyle(SettingsButtonStyle(kind: .destructive))
                        .disabled(watched.isEmpty)
                    }
                }
            }
        }

        SettingsGroup("Le reste") {
            SettingRow(icon: "film.fill", title: "Films et séries du disque",
                       detail: localSize > 0 ? "\(Fmt.bytes(localSize)) · en lecture seule, Lumio n'y touche pas" : "Aucun") { EmptyView() }
            RowDivider()
            SettingRow(icon: "archivebox.fill", title: "Cache",
                       detail: "\(cacheSize > 0 ? Fmt.bytes(cacheSize) : "Vide") · copies temporaires des MKV, vignettes, sous-titres extraits") {
                Button("Vider le cache") {
                    // La copie en cours de lecture est épargnée.
                    LocalTools.clearCache(keeping: state.playing?.url)
                    refreshCacheSize()
                }
                .disabled(cacheSize == 0)
            }
        }
        .onAppear { refreshCacheSize() }
        .confirmationDialog(
            "Mettre à la corbeille \(watched.count) vidéo(s) vue(s), soit \(Fmt.bytes(watchedSize)) ?",
            isPresented: $confirmWatched
        ) {
            Button("Mettre à la corbeille", role: .destructive) { watched.forEach { library.remove($0) } }
        } message: {
            Text("Seuls les téléchargements de Lumio sont concernés. Ils restent récupérables dans la corbeille.")
        }
        .confirmationDialog(
            "Mettre à la corbeille « \(pendingDelete?.title ?? "") » ?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
        ) {
            Button("Mettre à la corbeille", role: .destructive) {
                if let item = pendingDelete { library.remove(item) }
                pendingDelete = nil
            }
        } message: {
            Text("\(Fmt.bytes(pendingDelete?.size)) seront libérés une fois la corbeille vidée.")
        }
    }

    private func refreshCacheSize() {
        Task.detached(priority: .utility) {
            let size = LocalTools.cacheSize()
            await MainActor.run { cacheSize = size }
        }
    }
}
