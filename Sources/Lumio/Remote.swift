import SwiftUI
import Network

// Télécommande : Lumio sert sur le réseau local une petite page web qu'un téléphone ouvre en
// scannant un QR code. La page pilote la lecture, la navigation et la recherche.
//
// Garde-fous :
// - éteinte par défaut, elle ne s'allume que sur demande (Réglages ou panneau « Télécommande ») ;
// - chaque appel porte un jeton aléatoire, transmis au téléphone par le QR code ;
// - seules les adresses d'un réseau privé sont servies ;
// - la liste des commandes est fermée : rien ici ne touche aux fichiers, aux réglages, aux clés ou
//   aux téléchargements, et aucun chemin du disque ne sort de l'app.
// C'est du HTTP simple, pensé pour le réseau de la maison.

@MainActor
final class RemoteControl: ObservableObject {
    static let shared = RemoteControl()
    static let enabledKey = "remoteEnabled"
    static let defaultPort: UInt16 = 8642

    @Published private(set) var running = false
    @Published private(set) var failure: String?
    @Published private(set) var address: String?
    @Published private(set) var port: UInt16 = 0
    @Published private(set) var token = ""

    /// Dernier appel reçu d'un téléphone. Volontairement non publié : une interrogation par seconde
    /// ne doit rien redessiner dans l'app, surtout pas sous le lecteur.
    private(set) var lastContact: Date?

    private weak var state: AppState?
    private var server: RemoteServer?
    private var monitor: NWPathMonitor?
    private var triedAnyPort = false

    /// Sous le pilote de test, la télécommande ne démarre jamais d'après les réglages de
    /// l'utilisateur : seulement sur un argument de lancement, sur la boucle locale, sans rien écrire.
    private let testing = ProcessInfo.processInfo.environment["LUMIO_DEBUG"] != nil
    private var testPort: UInt16? {
        guard testing else { return nil }
        let value = UserDefaults.standard.integer(forKey: "remoteTestPort")
        return value > 0 && value < 65536 ? UInt16(value) : nil
    }

    var isEnabled: Bool { testing ? testPort != nil : UserDefaults.standard.bool(forKey: Self.enabledKey) }

    /// Adresse à ouvrir sur le téléphone. Le jeton voyage dans le fragment : il n'est jamais envoyé
    /// dans une requête de page, la page le garde et le joint à ses appels.
    var link: String? {
        guard running, let address else { return nil }
        return "http://\(address):\(port)/#\(token)"
    }

    var phoneConnected: Bool { lastContact.map { Date().timeIntervalSince($0) < 5 } ?? false }

    func install(_ state: AppState) {
        self.state = state
        if isEnabled { start() }
    }

    func setEnabled(_ on: Bool) {
        guard !testing else { return }
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        if on { start() } else { stop() }
    }

    /// Change le jeton : les téléphones déjà reliés doivent scanner le nouveau QR code.
    func renewLink() {
        guard !testing else { return }
        token = Self.newToken()
        UserDefaults.standard.set(token, forKey: "remoteToken")
        lastContact = nil
    }

    private static func newToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    private func start() {
        guard server == nil else { return }
        if testing {
            token = UserDefaults.standard.string(forKey: "remoteTestToken") ?? Self.newToken()
        } else if let saved = UserDefaults.standard.string(forKey: "remoteToken"), saved.count == 32 {
            token = saved
        } else {
            token = Self.newToken()
            UserDefaults.standard.set(token, forKey: "remoteToken")
        }
        triedAnyPort = false
        listen(on: testPort ?? Self.defaultPort)
        refreshAddress()
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.refreshAddress() }
        }
        monitor.start(queue: .global(qos: .utility))
        self.monitor = monitor
    }

    private func listen(on wanted: UInt16) {
        failure = nil
        let server = RemoteServer(port: wanted, loopbackOnly: testing) { [weak self] request in
            await self?.respond(to: request) ?? .init(status: 503)
        }
        server.onReady = { [weak self] port in
            Task { @MainActor in
                self?.port = port
                self?.running = true
            }
        }
        server.onFailure = { [weak self] message in
            Task { @MainActor in self?.listenFailed(message) }
        }
        self.server = server
        server.start()
    }

    private func listenFailed(_ message: String) {
        server?.stop()
        server = nil
        running = false
        // Port habituel déjà pris : on laisse le système en choisir un autre, une seule fois.
        if !triedAnyPort, !testing {
            triedAnyPort = true
            listen(on: 0)
        } else {
            failure = L("La télécommande n'a pas pu démarrer ({0}).", message)
        }
    }

    private func stop() {
        server?.stop()
        server = nil
        monitor?.cancel()
        monitor = nil
        running = false
        failure = nil
        lastContact = nil
    }

    private func refreshAddress() {
        let found = testing ? "127.0.0.1" : Self.localAddress()
        if found != address { address = found }
    }

    /// Adresse IPv4 de ce Mac sur le réseau local (Wi-Fi ou Ethernet en priorité).
    private static func localAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var candidates: [(name: String, address: String)] = []
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let socket = entry.ifa_addr, socket.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socket, socklen_t(socket.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let address = String(cString: host)
            guard RemoteServer.isPrivate(ipv4: address) else { continue }
            candidates.append((String(cString: entry.ifa_name), address))
        }
        return (candidates.first { $0.name.hasPrefix("en") } ?? candidates.first)?.address
    }

    // MARK: Requêtes

    private func respond(to request: RemoteServer.Request) -> RemoteServer.Response {
        if request.method == "GET", request.path == "/" {
            return .init(type: "text/html; charset=utf-8", body: Data(RemotePage.html.utf8), page: true)
        }
        guard request.path.hasPrefix("/api/") else { return .init(status: 404) }
        guard !token.isEmpty, request.headers["x-lumio-token"] == token else { return .init(status: 401) }
        guard let state else { return .init(status: 503) }
        lastContact = Date()

        switch (request.method, request.path) {
        case ("GET", "/api/state"):
            return .json(snapshot(state))
        case ("GET", "/api/list"):
            let videos = list(named: request.query["name"] ?? "", in: state)
            return .json(["items": videos.prefix(60).map(Self.item)])
        case ("POST", "/api/cmd"):
            guard let body = try? JSONSerialization.jsonObject(with: request.body) as? [String: Any],
                  let command = body["c"] as? String else { return .init(status: 400) }
            // Le téléphone a pris la main : le panneau du QR code a fait son travail. Il se retire
            // avant la commande, sinon il capterait la touche envoyée.
            if state.remotePanelOpen { state.remotePanelOpen = false }
            guard perform(command, value: body["v"], in: state) else { return .init(status: 400) }
            return .json(snapshot(state))
        default:
            return .init(status: 404)
        }
    }

    private static let tabs: [String: AppState.Tab] = [
        "home": .home, "subscriptions": .subscriptions, "categories": .categories,
        "local": .local, "library": .library, "downloads": .downloads,
    ]

    private func list(named name: String, in state: AppState) -> [VideoSummary] {
        switch name {
        case "results": return state.results
        case "subs": return state.subscriptions.feed
        case "later": return state.watchLater.videos
        case "queue": return state.queue.videos
        default: return []
        }
    }

    /// Vidéo présente dans une des listes que le téléphone peut afficher.
    private func known(_ id: String, in state: AppState) -> VideoSummary? {
        (state.results + state.subscriptions.feed + state.watchLater.videos + state.queue.videos).first { $0.id == id }
    }

    private static func item(_ video: VideoSummary) -> [String: Any] {
        [
            "id": video.id,
            "title": video.title,
            "meta": video.subtitleLine,
            "duration": Fmt.duration(video.duration),
            "thumb": video.cardImages.first { $0.scheme == "https" }?.absoluteString ?? "",
        ]
    }

    /// État lu par le téléphone. Lecture seule : rien n'est modifié ici.
    private func snapshot(_ state: AppState) -> [String: Any] {
        var result: [String: Any] = [
            "tab": Self.tabs.first { $0.value == state.tab }?.key ?? (state.tab == .search ? "search" : "settings"),
            "tv": TVMode.isOn,
            "search": [
                "query": state.searchedQuery,
                "busy": state.searching,
                "error": state.searchError ?? "",
                "stamp": "\(state.searchedQuery)|\(state.results.count)|\(state.results.first?.id ?? "")",
            ],
            "counts": ["subs": state.subscriptions.feed.count, "later": state.watchLater.videos.count,
                       "queue": state.queue.videos.count],
            // Change dès que la file change, même à nombre égal (ordre, remplacement).
            "queueStamp": state.queue.videos.map(\.id).joined(separator: ","),
            "loading": state.streamLoading != nil || state.localPreparing != nil,
        ]
        if let media = state.playing {
            let model = KeyRouter.shared.player
            var player: [String: Any] = [
                "id": media.id,
                "title": media.video.title,
                "channel": media.video.channel ?? media.detailLine,
                "thumb": media.isStream ? (media.video.cardImages.first { $0.scheme == "https" }?.absoluteString ?? "") : "",
                "hasNext": state.queue.videos.first != nil || media.upNext != nil || media.nextLocalPath != nil,
                "next": state.queue.videos.first?.title ?? (media.nextLocalPath == nil ? media.upNext?.title : nil) ?? "",
            ]
            if let model, model.media.id == media.id {
                // Pendant un changement de vidéo, la durée peut ne pas être encore un nombre : le JSON ne l'accepte pas.
                player["time"] = model.time.isFinite ? model.time : 0
                player["duration"] = model.duration.isFinite ? model.duration : 0
                player["playing"] = model.isPlaying
                player["buffering"] = model.isBuffering
                player["volume"] = Double(model.volume)
                player["chapter"] = model.chapter(at: model.time)?.title ?? ""
                player["skipped"] = model.skipped?.label ?? ""
                player["skippable"] = model.skipped == nil ? (model.skippable?.skipTitle ?? "") : ""
            }
            result["player"] = player
        }
        return result
    }

    /// Exécute une commande de la liste fermée. Renvoie faux si elle est inconnue ou mal formée.
    private func perform(_ command: String, value: Any?, in state: AppState) -> Bool {
        let player = state.playing == nil ? nil : KeyRouter.shared.player
        let number = (value as? NSNumber)?.doubleValue
        switch command {
        case "toggle":
            player?.togglePlay()
        case "seekby":
            guard let number, abs(number) <= 600 else { return false }
            player?.seek(by: number)
        case "seekto":
            guard let number, (0...1).contains(number), let player, player.duration > 0 else { return number != nil }
            player.seek(to: player.duration * number)
        case "volume":
            guard let number, (0...1).contains(number) else { return false }
            player?.volume = Float(number)
        case "mute":
            player?.toggleMute()
        case "unskip":
            player?.unskip()
        case "skipnow":
            player?.skipNow()
        case "next":
            if let media = state.playing, state.queue.videos.first != nil || media.upNext != nil || media.nextLocalPath != nil {
                player?.playNextNow()
            }
        case "close":
            state.playing = nil
        case "key":
            let codes: [String: UInt16] = ["left": 123, "right": 124, "down": 125, "up": 126, "ok": 36, "back": 53]
            guard let name = value as? String, let code = codes[name] else { return false }
            let handled = KeyRouter.shared.remote(keyCode: code)
            if name == "back", !handled { state.goBack() }
        case "scroll":
            guard let number, abs(number) <= 1, let content = FocusNav.mainWindow?.contentView else { return number != nil }
            FocusNav.scrollPage(by: CGFloat(number), in: content)
        case "tab":
            guard let name = value as? String, let tab = Self.tabs[name] else { return false }
            state.playing = nil
            state.detail = nil
            state.localSeries = nil
            state.localMovie = nil
            state.queueOpen = false
            if tab == .categories { state.category = nil }
            state.tab = tab
        case "search":
            guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, text.count <= 200 else { return false }
            state.query = text
            state.runSearch()
        case "watch":
            // Seule une vidéo déjà présente dans une liste de l'app peut être lancée.
            guard let id = value as? String, let video = known(id, in: state) else { return false }
            Task { await state.watch(video) }
        case "queue", "queuenext":
            // Même règle que pour lancer : seule une vidéo déjà listée par l'app entre dans la file.
            guard let id = value as? String, let video = known(id, in: state) else { return false }
            state.enqueue(video, next: command == "queuenext")
        case "unqueue":
            guard let id = value as? String, state.queue.contains(id) else { return false }
            state.queue.remove(id)
        case "playqueue":
            guard !state.queue.videos.isEmpty else { return false }
            Task { await state.playQueueHead() }
        case "tv":
            // Sous le pilote de test, le réglage de l'utilisateur n'est pas touché.
            if !testing { TVMode.toggle() }
        default:
            return false
        }
        return true
    }
}

// MARK: - Serveur

/// Serveur HTTP minimal : une requête par connexion, taille bornée, réponse puis fermeture.
final class RemoteServer {
    struct Request {
        let method: String
        let path: String
        let query: [String: String]
        let headers: [String: String]
        let body: Data
    }

    struct Response {
        var status = 200
        var type = "application/json; charset=utf-8"
        var body = Data()
        /// Vrai pour la page elle-même : elle reçoit une politique de contenu stricte.
        var page = false

        static func json(_ object: [String: Any]) -> Response {
            Response(body: (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8))
        }
    }

    typealias Handler = (Request) async -> Response

    var onReady: ((UInt16) -> Void)?
    var onFailure: ((String) -> Void)?

    private static let limit = 64 * 1024
    private let port: UInt16
    private let loopbackOnly: Bool
    private let handler: Handler
    private let queue = DispatchQueue(label: "lumio.remote")
    private var listener: NWListener?

    init(port: UInt16, loopbackOnly: Bool, handler: @escaping Handler) {
        self.port = port
        self.loopbackOnly = loopbackOnly
        self.handler = handler
    }

    func start() {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let wanted = NWEndpoint.Port(rawValue: port) ?? .any
        if loopbackOnly {
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: wanted)
        }
        do {
            let listener = try loopbackOnly ? NWListener(using: parameters) : NWListener(using: parameters, on: wanted)
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                switch state {
                case .ready: self?.onReady?(listener?.port?.rawValue ?? 0)
                case .failed(let error): self?.onFailure?(error.localizedDescription)
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            onFailure?(error.localizedDescription)
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func accept(_ connection: NWConnection) {
        guard Self.isPrivate(connection.endpoint) else { connection.cancel(); return }
        connection.start(queue: queue)
        // Une connexion qui traîne est coupée : personne ne garde une prise ouverte.
        queue.asyncAfter(deadline: .now() + 15) { connection.cancel() }
        read(connection, buffer: Data())
    }

    private func read(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, finished, error in
            guard let self else { connection.cancel(); return }
            var buffer = buffer
            if let data { buffer.append(data) }
            guard buffer.count <= Self.limit else { self.send(.init(status: 413), on: connection); return }
            switch Self.parse(buffer) {
            case .request(let request):
                Task {
                    let response = await self.handler(request)
                    self.queue.async { self.send(response, on: connection) }
                }
            case .invalid:
                self.send(.init(status: 400), on: connection)
            case .incomplete:
                if finished || error != nil { connection.cancel() } else { self.read(connection, buffer: buffer) }
            }
        }
    }

    private enum Parsed {
        case request(Request)
        case incomplete
        case invalid
    }

    private static func parse(_ buffer: Data) -> Parsed {
        guard let split = buffer.range(of: Data("\r\n\r\n".utf8)) else { return .incomplete }
        guard let head = String(data: buffer[buffer.startIndex..<split.lowerBound], encoding: .utf8) else { return .invalid }
        var lines = head.components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ")
        guard first.count == 3, first[2].hasPrefix("HTTP/1.") else { return .invalid }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { return .invalid }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? -1
        guard length >= 0, length <= limit else { return .invalid }
        let body = buffer[split.upperBound...]
        guard body.count >= length else { return .incomplete }
        let target = String(first[1])
        guard let parts = URLComponents(string: target), target.hasPrefix("/") else { return .invalid }
        var query: [String: String] = [:]
        for entry in parts.queryItems ?? [] { query[entry.name] = entry.value ?? "" }
        return .request(Request(method: String(first[0]), path: parts.path, query: query,
                                headers: headers, body: Data(body.prefix(length))))
    }

    private func send(_ response: Response, on connection: NWConnection) {
        let reasons = [200: "OK", 400: "Bad Request", 401: "Unauthorized", 404: "Not Found", 413: "Payload Too Large", 503: "Service Unavailable"]
        var head = "HTTP/1.1 \(response.status) \(reasons[response.status] ?? "Error")\r\n"
        head += "Content-Type: \(response.type)\r\n"
        head += "Content-Length: \(response.body.count)\r\n"
        head += "Connection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\n"
        if response.page {
            // La page ne charge rien d'extérieur, hormis les vignettes des vidéos.
            head += "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src https: data:; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'\r\n"
        }
        head += "\r\n"
        connection.send(content: Data(head.utf8) + response.body, completion: .contentProcessed { _ in connection.cancel() })
    }

    // MARK: Adresses

    /// Vrai pour un pair du réseau local : adresses privées, lien local, ou ce Mac lui-même.
    static func isPrivate(_ endpoint: NWEndpoint) -> Bool {
        guard case .hostPort(let host, _) = endpoint else { return false }
        switch host {
        case .ipv4(let address):
            return isPrivate(bytes: [UInt8](address.rawValue))
        case .ipv6(let address):
            if let mapped = address.asIPv4 { return isPrivate(bytes: [UInt8](mapped.rawValue)) }
            let bytes = [UInt8](address.rawValue)
            guard bytes.count == 16 else { return false }
            if address == .loopback { return true }
            // fe80::/10 (lien local) et fc00::/7 (adresses locales uniques).
            return (bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80) || bytes[0] & 0xfe == 0xfc
        default:
            return false
        }
    }

    static func isPrivate(ipv4 text: String) -> Bool {
        let parts = text.split(separator: ".").compactMap { UInt8($0) }
        return parts.count == 4 && isPrivate(bytes: parts)
    }

    private static func isPrivate(bytes: [UInt8]) -> Bool {
        guard bytes.count == 4 else { return false }
        switch (bytes[0], bytes[1]) {
        case (10, _), (127, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        default: return false
        }
    }
}
