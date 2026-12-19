import SwiftUI

// Commentaires YouTube d'une vidéo, affichés dans une colonne à droite du lecteur.
// Ils ne sont demandés à YouTube qu'à l'ouverture du panneau, une fois par tri et par lecture.

struct VideoComment: Identifiable, Hashable {
    let id: String
    let author: String
    let avatar: URL?
    let text: String
    let likes: Int
    let date: Date?
    let pinned: Bool
    let byUploader: Bool
    /// Cœur donné par l'auteur de la vidéo.
    let hearted: Bool
}

enum CommentSort: String, CaseIterable {
    case top, new

    var label: String { self == .top ? L("Les plus aimés") : L("Les plus récents") }
}

extension Engine {
    /// Les premiers commentaires d'une vidéo, sans leurs réponses, avec le nombre total annoncé par YouTube.
    static func comments(videoID: String, sort: CommentSort, limit: Int = 60) async throws -> (comments: [VideoComment], total: Int?) {
        let root = try await json([
            "--skip-download", "--write-comments", "--no-playlist",
            "--extractor-args", "youtube:max_comments=\(limit),\(limit),0,0;comment_sort=\(sort.rawValue)",
            "https://www.youtube.com/watch?v=\(videoID)",
        ])
        let list = ((root["comments"] as? [[String: Any]]) ?? []).compactMap { entry -> VideoComment? in
            guard let id = entry["id"] as? String, let text = entry["text"] as? String,
                  (entry["parent"] as? String ?? "root") == "root" else { return nil }
            let clean = text.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return nil }
            return VideoComment(
                id: id,
                author: (entry["author"] as? String) ?? "",
                avatar: (entry["author_thumbnail"] as? String).flatMap(URL.init(string:)),
                text: clean,
                likes: (entry["like_count"] as? NSNumber)?.intValue ?? 0,
                date: (entry["timestamp"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) },
                pinned: entry["is_pinned"] as? Bool ?? false,
                byUploader: entry["author_is_uploader"] as? Bool ?? false,
                hearted: entry["is_favorited"] as? Bool ?? false
            )
        }
        return (list, (root["comment_count"] as? NSNumber)?.intValue)
    }
}

/// Colonne des commentaires, à droite de l'image.
struct CommentsPanel: View {
    @ObservedObject var model: PlayerModel

    private static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Lang.locale
        formatter.unitsStyle = .full
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(L("Commentaires")).font(.system(size: 14, weight: .bold))
                if let total = model.commentsTotal, total > 0 {
                    Text(Fmt.compact(total)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.dim)
                }
                Spacer(minLength: 8)
                Button { model.panel = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.dim)
                        .frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Fermer"))
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)

            HStack(spacing: 6) {
                ForEach(CommentSort.allCases, id: \.self) { sort in
                    Button { model.loadComments(sort: sort) } label: {
                        Text(sort.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(model.commentSort == sort ? Color.black : Color.white)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(model.commentSort == sort ? Color.white : Color.white.opacity(0.1), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 10)

            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)

            if model.commentsLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("Chargement des commentaires…")).font(.system(size: 12.5)).foregroundStyle(Theme.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = model.commentsError {
                VStack(spacing: 10) {
                    Text(error).font(.system(size: 12.5)).foregroundStyle(Theme.dim)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Button(L("Réessayer")) { model.loadComments(sort: model.commentSort, force: true) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.comments.isEmpty {
                Text(L("Aucun commentaire sur cette vidéo."))
                    .font(.system(size: 12.5)).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(model.comments) { comment in row(comment) }
                    }
                    .padding(16)
                }
            }
        }
        .frame(width: 400)
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear { model.loadComments(sort: model.commentSort) }
    }

    private func row(_ comment: VideoComment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: comment.avatar) { image in image.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.1) }
                .frame(width: 30, height: 30)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 4) {
                if comment.pinned {
                    Label(L("Épinglé"), systemImage: "pin.fill").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.dim)
                }
                HStack(spacing: 6) {
                    Text(comment.author)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(comment.byUploader ? Theme.accent : Color.white)
                        .lineLimit(1)
                    if let date = comment.date {
                        Text(Self.relative.localizedString(for: date, relativeTo: Date()))
                            .font(.system(size: 11)).foregroundStyle(Theme.faint).lineLimit(1)
                    }
                }
                Text(comment.text)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if comment.likes > 0 || comment.hearted {
                    HStack(spacing: 10) {
                        if comment.likes > 0 {
                            Label(Fmt.compact(comment.likes), systemImage: "hand.thumbsup").font(.system(size: 11)).foregroundStyle(Theme.dim)
                        }
                        if comment.hearted {
                            Image(systemName: "heart.fill").font(.system(size: 10)).foregroundStyle(Theme.accent)
                                .help(L("Aimé par l'auteur de la vidéo"))
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}
