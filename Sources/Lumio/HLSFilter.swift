import AVFoundation

// Impose une définition à un flux adaptatif YouTube.
// AVPlayer choisit lui-même la variante d'après le débit mesuré et n'accepte qu'un plafond. Pour
// qu'un choix dans le menu Qualité soit respecté, on lui sert la liste des variantes réduite à la
// seule définition voulue : la liste passe par ce délégué (adresse en « lumio-hls »), les morceaux
// de vidéo restent demandés directement à YouTube.

final class HLSVariantFilter: NSObject, AVAssetResourceLoaderDelegate {
    static let scheme = "lumio-hls"
    static let queue = DispatchQueue(label: "lumio.hls-filter")

    private let original: URL
    private let height: Int

    init(original: URL, height: Int) {
        self.original = original
        self.height = height
    }

    /// La même adresse sous le schéma que ce délégué intercepte.
    static func wrap(_ url: URL) -> URL {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.scheme = scheme
        return parts?.url ?? url
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        guard loadingRequest.request.url?.scheme == Self.scheme else { return false }
        let source = original
        let wanted = height
        URLSession.shared.dataTask(with: source) { data, _, error in
            guard let data, let text = String(data: data, encoding: .utf8) else {
                loadingRequest.finishLoading(with: error ?? URLError(.badServerResponse))
                return
            }
            let filtered = Self.filter(text, height: wanted, base: source)
            loadingRequest.contentInformationRequest?.contentType = "public.m3u-playlist"
            loadingRequest.contentInformationRequest?.isByteRangeAccessSupported = false
            loadingRequest.dataRequest?.respond(with: Data(filtered.utf8))
            loadingRequest.finishLoading()
        }.resume()
        return true
    }

    /// Ne garde que les variantes de la définition voulue, ou de la plus haute en dessous quand
    /// elle n'existe pas. À définition égale, le H.264 passe devant : le Mac le décode sans effort.
    static func filter(_ playlist: String, height: Int, base: URL) -> String {
        let lines = playlist.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .newlines) }
        func variantHeight(_ line: String) -> Int? {
            guard let range = line.range(of: #"RESOLUTION=\d+x(\d+)"#, options: .regularExpression) else { return nil }
            return Int(line[range].split(separator: "x").last ?? "")
        }
        let heights = lines.filter { $0.hasPrefix("#EXT-X-STREAM-INF") }.compactMap(variantHeight)
        guard let target = heights.filter({ $0 <= height }).max() ?? heights.min() else { return playlist }
        let hasH264 = lines.contains { $0.hasPrefix("#EXT-X-STREAM-INF") && variantHeight($0) == target && $0.contains("avc1") }

        var output: [String] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                let uri = index + 1 < lines.count ? lines[index + 1] : ""
                if variantHeight(line) == target, !hasH264 || line.contains("avc1") {
                    output.append(line)
                    output.append(URL(string: uri, relativeTo: base)?.absoluteString ?? uri)
                }
                index += 2
            } else {
                output.append(line)
                index += 1
            }
        }
        return output.joined(separator: "\n")
    }
}
