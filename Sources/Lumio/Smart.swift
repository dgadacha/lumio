import SwiftUI

// Deux usages de Claude à la demande : comprendre une recherche écrite en langage courant,
// et répondre à une question sur la vidéo en cours à partir de ses sous-titres.

// MARK: - Recherche en langage naturel

/// Ce que Claude a compris d'une demande : des mots-clés et quelques filtres.
struct SmartQuery: Hashable {
    var query: String
    /// Bornes de durée en minutes ; 0 quand la demande n'en fixe pas.
    var minMinutes = 0
    var maxMinutes = 0
    /// « any », « day », « week », « month » ou « year ».
    var recency = "any"

    /// Résumé affiché au-dessus des résultats, pour montrer ce qui a été compris.
    var summary: String {
        var parts = [L("« {0} »", query)]
        if minMinutes > 0, maxMinutes > 0 { parts.append(L("entre {0} et {1} min", minMinutes, maxMinutes)) }
        else if maxMinutes > 0 { parts.append(L("moins de {0} min", maxMinutes)) }
        else if minMinutes > 0 { parts.append(L("plus de {0} min", minMinutes)) }
        switch recency {
        case "day": parts.append(L("depuis hier"))
        case "week": parts.append(L("cette semaine"))
        case "month": parts.append(L("ce mois-ci"))
        case "year": parts.append(L("cette année"))
        default: break
        }
        return parts.joined(separator: " · ")
    }

    var hasFilters: Bool { minMinutes > 0 || maxMinutes > 0 || recency != "any" }

    /// Ce qu'on donne au moteur : les mots-clés seuls, ou une recherche YouTube filtrée.
    /// Les codes de filtre (date, durée) ont été vérifiés auprès de YouTube ; la durée exacte est
    /// ensuite contrôlée vidéo par vidéo, YouTube ne connaissant que trois tranches.
    var target: String { target(medium: false) }

    /// Une borne haute au-delà de 20 minutes laisse passer surtout des vidéos longues : une seconde
    /// recherche, limitée à la tranche « 4 à 20 minutes » de YouTube, complète alors la première.
    var extraTarget: String? {
        maxMinutes > 20 && minMinutes < 20 ? target(medium: true) : nil
    }

    private func target(medium: Bool) -> String {
        let dates = ["day": 2, "week": 3, "month": 4, "year": 5]
        var filters: [UInt8] = []
        if let date = dates[recency] { filters += [0x08, UInt8(date)] }
        filters += [0x10, 0x01] // vidéos seulement
        if medium { filters += [0x18, 3] }
        else if maxMinutes > 0, maxMinutes <= 4 { filters += [0x18, 1] }
        else if minMinutes >= 20 { filters += [0x18, 2] }
        else if minMinutes >= 4, maxMinutes > 0, maxMinutes <= 20 { filters += [0x18, 3] }
        guard hasFilters else { return query }
        let code = Data([0x12, UInt8(filters.count)] + filters).base64EncodedString()
        var parts = URLComponents(string: "https://www.youtube.com/results")
        parts?.queryItems = [URLQueryItem(name: "search_query", value: query), URLQueryItem(name: "sp", value: code)]
        return parts?.url?.absoluteString ?? query
    }

    func accepts(_ video: VideoSummary) -> Bool {
        guard minMinutes > 0 || maxMinutes > 0 else { return true }
        guard let duration = video.duration else { return false }
        if minMinutes > 0, duration < Double(minMinutes) * 60 { return false }
        if maxMinutes > 0, duration > Double(maxMinutes) * 60 { return false }
        return true
    }
}

// MARK: - Question à la vidéo

struct VideoAnswer: Hashable {
    struct Moment: Hashable {
        let seconds: Double
        let label: String
    }
    let text: String
    let moments: [Moment]
}

enum Transcript {
    /// Texte horodaté d'un fichier de sous-titres, par blocs d'une trentaine de secondes.
    /// Les sous-titres automatiques répètent chaque ligne d'une réplique à l'autre : les doublons sont retirés.
    static func build(vtt: String, limit: Int = 150_000) -> (text: String, truncated: Bool) {
        var blocks: [(start: Double, words: [String])] = []
        var lastLine = ""
        var start: Double?
        for raw in vtt.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            if raw.contains("-->") {
                start = seconds(String(raw.prefix { $0 != " " }))
                continue
            }
            guard let begin = start else { continue }
            let line = raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
                .trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, line != lastLine, Int(line) == nil else { continue }
            lastLine = line
            if let last = blocks.last, begin - last.start < 30 {
                blocks[blocks.count - 1].words.append(line)
            } else {
                blocks.append((begin, [line]))
            }
        }
        var text = ""
        for block in blocks {
            let line = "[\(Int(block.start))] \(block.words.joined(separator: " "))\n"
            if text.count + line.count > limit { return (text, true) }
            text += line
        }
        return (text, false)
    }

    /// Aperçu de la transcription pour proposer des questions : des blocs pris à intervalles réguliers.
    static func sample(_ text: String, limit: Int = 30_000) -> String {
        guard text.count > limit else { return text }
        let lines = text.split(separator: "\n")
        let wanted = max(1, lines.count * limit / text.count)
        let step = Double(lines.count) / Double(wanted)
        return (0..<wanted).map { String(lines[min(Int(Double($0) * step), lines.count - 1)]) }.joined(separator: "\n") + "\n"
    }

    private static func seconds(_ stamp: String) -> Double? {
        let parts = stamp.replacingOccurrences(of: ",", with: ".").split(separator: ":").compactMap { Double($0) }
        guard parts.count == 2 || parts.count == 3 else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }
}

/// Panneau du lecteur : une question, la réponse, et les passages où aller.
struct AskPanel: View {
    @ObservedObject var model: PlayerModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(L("Demander à la vidéo")).font(.system(size: 14, weight: .bold))
            }
            HStack(spacing: 8) {
                TextField(model.askPlaceholder, text: $model.askText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($focused)
                    .onSubmit { model.askActivate() }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.3)))
                Button { model.submitAsk() } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 24))
                        .foregroundStyle(model.askText.trimmingCharacters(in: .whitespaces).isEmpty ? Theme.faint : Color.white)
                }
                .buttonStyle(.plain)
                .disabled(model.askBusy)
            }
            if model.askBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("Claude lit les sous-titres…")).font(.system(size: 12)).foregroundStyle(Theme.dim)
                }
            } else if let error = model.askError {
                Text(error).font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            } else if let answer = model.askAnswer {
                Text(answer.text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                if !answer.moments.isEmpty {
                    VStack(spacing: 2) {
                        ForEach(Array(answer.moments.enumerated()), id: \.offset) { index, moment in
                            Button { model.askSelection = index; model.askJump() } label: {
                                HStack(spacing: 10) {
                                    Text(Fmt.duration(moment.seconds))
                                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                                        .foregroundStyle(Theme.accent)
                                        .frame(width: 58, alignment: .leading)
                                    Text(moment.label).font(.system(size: 12.5)).lineLimit(2)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 6)
                                .background(Color.white.opacity(index == model.askSelection ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 5))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text(L("↑ ↓ pour choisir, Entrée pour y aller")).font(.system(size: 11)).foregroundStyle(Theme.faint)
                }
            } else {
                if model.askSuggesting {
                    if model.askIdeasLoading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(L("Claude prépare des questions sur cette vidéo…")).font(.system(size: 12)).foregroundStyle(Theme.dim)
                        }
                    }
                    VStack(spacing: 2) {
                        ForEach(Array(model.askIdeas.enumerated()), id: \.offset) { index, suggestion in
                            Button { model.ask(suggestion: index) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "text.bubble").font(.system(size: 11)).foregroundStyle(Theme.dim)
                                    Text(suggestion).font(.system(size: 12.5)).lineLimit(2).multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 6)
                                .background(Color.white.opacity(index == model.askSelection ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 5))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Text(L("Les sous-titres de la vidéo sont envoyés à Claude à l'ouverture de ce panneau, puis avec chaque question."))
                    .font(.system(size: 11)).foregroundStyle(Theme.faint).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 430, alignment: .leading)
        .onAppear { focused = true; model.loadAskIdeas() }
    }
}
