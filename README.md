<div align="center">

<img src="docs/icon.png" width="128" alt="Lumio icon">

<h1><img src="docs/wordmark.png" width="340" alt="Lumio"></h1>

**A local YouTube client for macOS, designed like a streaming service.**

Browse a catalog laid out in rows, start streaming right away, or download
in the format of your choice to watch offline.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-FA3C20?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-1E1E22)
![yt-dlp engine](https://img.shields.io/badge/engine-yt--dlp-FA3C20)
![MIT license](https://img.shields.io/badge/license-MIT-1E1E22)

<img src="docs/screenshots/en/home.jpg" alt="Lumio's home screen: featured banner, followed channels in the sidebar and rows of videos">

**[Manual: installing and getting started with Lumio](https://dgadacha.github.io/lumio/)** (in French)

</div>

**English** · [Français](README.fr.md)

The interface is available in English and French and follows your Mac's language.

## Features

| | |
|---|---|
| **Home screen in rows** | A “Featured” banner, then horizontal rows by theme, editable in the settings, that you can reorder or hide as you like. |
| **Navigation** | Back and forward as in a browser, a command palette (`⌘K`), arrow-key navigation between cards, channel pages with banner and avatar. |
| **Categories** | A tab for browsing by theme (documentaries, history, live music…) or by channel (ARTE, France Culture, CNRS…). |
| **Search** | By keyword, or by pasting the link to a video, a playlist or a channel. |
| **Movies and shows on your disk** | Lumio scans your folders, sorts your files by show and by season, and plays them, MKV included. Each title has its own page, with synopsis and genres. |
| **Instant playback** | A “Watch” button streams the video without downloading anything, and picks up where you left off. |
| **Downloads your way** | Video or audio only, resolution up to 4K/8K, codec, dubbed audio track, subtitles, chapters. |
| **Offline library** | Everything you download plays without a connection, and picks up where you left off. |
| **Built-in player** | Clean controls, Audio and Subtitles panels, episode picker, autoplay, speed, streaming quality, full screen, mini player and keyboard shortcuts. |
| **Up next** | A queue: add videos from a card, a detail page or your phone, and they play one after another in the order you choose. |
| **TV mode and remote control** | The interface scales up for a television, and a phone controls it after scanning a QR code, with nothing to install. |
| **Subscriptions and “Watch later”** | Follow channels to find their latest videos on the home screen, and set videos aside. |
| **Posters (TMDB), optional** | With a free TMDB key: posters, backdrops and episode summaries for your movies and shows. |
| **Claude, optional** | With your API key: “For you” rows based on what you watch, and synopses for your movies and shows. |
| **Disk space** | What Lumio takes up, videos sorted by size, removal of videos you have already watched, cache clearing. |
| **Download queue** | Progress, speed, time remaining and cancellation, two downloads at a time. |

### Choosing the format, resolution and subtitles

<img src="docs/screenshots/en/detail.jpg" alt="A video's detail page with its download options">

Lumio reads the formats actually offered for each video and only shows the ones that exist.

| Option | Choices |
|---|---|
| Type | Video, or audio only |
| Resolution | Every one the video has, from 144p to 4K/8K |
| Video codec | H.264 (MP4), AV1 (MP4), VP9 (MKV) |
| Audio format | M4A, MP3, Opus, FLAC |
| Audio track | Original or dubbed, when the video offers several |
| Subtitles | Manual and automatic tracks, several languages at once |
| Extras | Embedded thumbnail and metadata, chapters, removal of sponsored segments |

### Watching, streamed or offline

The **Watch** button starts playback immediately: Lumio asks YouTube for its adaptive
stream and hands it to the system player. Quality adapts to your connection, up to 1080p, and can be
capped from the player. Subtitles load on demand. A downloaded video, on the other hand, plays without
a connection and in the resolution you chose, 4K included.

<img src="docs/screenshots/en/player.jpg" alt="The player: controls, chapter markers and the subtitles panel">

| Key | Action |
|---|---|
| `Space` | Play / pause |
| `←` `→` | Skip back / forward 10 seconds |
| `↑` `↓` | Volume |
| `F` | Full screen |
| `K` | Play / pause |
| `J` `L` | Skip back / forward 10 seconds |
| `M` | Mute or unmute |
| `1` to `9`, `0` | Jump to 10–90% of the video, or back to the start (top-row number keys) |
| Scroll wheel | Volume |
| Double-click | Full screen |
| `Esc` | Close the open panel, then leave full screen, then the player |

Each action comes with brief visual feedback in the center of the picture.

- **Info bar**: as soon as the pointer moves, the top of the picture shows the channel (avatar,
  subscribers, subscribe button), the title, the views, the year and the resolution being displayed,
  with shortcuts for **Watch later** and **Download**. Clicking
  the channel opens its page without interrupting the video, which moves to the mini player.
- **Pause screen**: after a moment on pause, the video introduces itself: title, channel, current
  chapter, description, time remaining and end time, and the next video one click away.
- **Chapters**: they are marked on the progress bar and named on hover.
- **Original language**: a YouTube video always starts in the language it was shot in, never in an
  automatic dub. Dubs remain available in the tracks menu.
- **Next video**: when a video ends, the next one in the list you came from (results, category,
  subscriptions, Watch later) starts after a countdown you can cancel. Configurable.
  If the queue is not empty, it goes first.
- **Sponsors skipped automatically**: sponsored segments, self-promotion, subscription reminders,
  intros and end credits flagged by the community are skipped during playback, streamed or
  offline. They are tinted green on the progress bar, and a **Go back** button, or the `Return` key,
  takes you back to the segment if you wanted to see it; while it is playing, the same
  button offers to skip it. Lumio only transmits the beginning
  of a hash of the video's identifier: the service cannot know which one you are watching.
  Configurable, with intros and credits set separately.

### Up next: the queue

<img src="docs/screenshots/en/queue.jpg" alt="The queue panel: three videos, with buttons to reorder and remove them">

- **Adding**: the button on a video's detail page, the button that appears when you hover over a card,
  or a right-click (**Add to queue**, *Ajouter à la file d'attente*, or **Play next**, *Lire juste après*,
  to put it at the front). From the phone, the **+** button on each video does the same thing. Every
  addition can be undone.
- **Playing in sequence**: the head of the queue takes priority over anything else that would follow,
  the next episode included. It appears in the **Up next** card on the pause screen and
  the countdown, and the “next” button in the player or on the remote starts it right away. A video
  that starts playing leaves the queue; a video YouTube no longer serves is dropped, and the next one
  takes its place.
- **Organizing**: the **Queue** button in the sidebar, or the palette, opens the panel:
  move up, move down, remove, play a video right away, play everything or clear everything. You can
  move through it with the arrow keys, like a detail page.
- The queue is kept from one launch to the next, on your Mac.

### Getting around

- **Sidebar**: the app's pages and the channels you follow are on the left. The button at the top of
  the sidebar, or `⌃⌘S`, collapses it into a column of icons; the app remembers your choice. Channel avatars are kept on disk
  (refreshed every fourteen days): they appear as soon as the app launches, without requesting anything again.
- **TV mode**: for a Mac connected to a television. The whole interface (text, cards, buttons,
  player controls, subtitles) grows by a single factor, calculated from the size of the
  screen, and the window goes full screen. Turn it on with the **TV mode** button in the sidebar,
  `⌃⌘T`, the palette or the Settings; after that, the arrow keys, Return and Esc are all you need to get around.
- **Featured, based on what you watch**: the video highlighted on the home screen is picked from
  your subscriptions' new releases, the suggestions drawn from your history, the channels you
  watch often and your latest search, leaving out what you have already seen and short-form
  videos. The reason is shown next to “Featured”. The choice is made on this Mac, with no extra request.
<img src="docs/screenshots/en/remote.jpg" width="320" alt="The remote on a phone: current video, directional pad">

- **Remote control on your phone**: Lumio displays a QR code (the **Remote** button, *Télécommande*, in
  the sidebar, the palette or the Settings); the phone scans it and opens a page that controls the app,
  with nothing to install. Play and pause, seeking, volume, next video, directional pad, pages,
  TV mode, and a search whose results play on the screen. It is off by default.
  Once enabled, Lumio listens on the local network (port 8642, plain HTTP): every call carries
  a secret link passed along by the QR code, only private-network addresses are served, and the
  page gives access to neither files, nor settings, nor downloads. Keep it to your home
  network; **New link** revokes the phones already paired.
- **Back and forward**: the arrows in the top bar, `⌘[` / `⌘]`, `⌘←` / `⌘→`, the side
  buttons of the mouse or a three-finger swipe take you back to the previous page, open detail page
  and scroll position included.
- **Command palette** (`⌘K`): a single field to go to a page, a followed channel, a
  category, a movie or show on your disk, a video you have already come across, or to start a search.
- **With the keyboard**: the arrow keys move between cards, `Return` opens the detail page, `Space` starts
  playback, `Esc` closes. `⌘F` or `/` puts the cursor in the search field; the down arrow leaves it.
  The arrow keys also move through buttons, open detail pages (episodes, seasons, download
  options) and the Settings: anything you can do with the keyboard, you can do from the remote.
- **Cards**: after a short hover, the video plays for a few seconds in the thumbnail, muted,
  and three buttons appear (watch, set aside, download). The channel name, below the
  card, leads to its page. A **Watched** badge marks videos watched to the end. The preview can be
  turned off in the settings.
- **Undo**: removing a video you had set aside, unsubscribing or moving a download to the
  Trash shows a message with **Undo**.

### Settings

<img src="docs/screenshots/en/settings.jpg" alt="Lumio's settings, Playback section">

The settings are organized into five sections: **Playback** (*Lecture*: autoplay, previews,
TV mode, remote), **Home** (*Accueil*: Claude's suggestions, rows), **Movies and shows** (*Films et
séries*: scanned folders, posters, descriptions), **Downloads** (*Téléchargements*: folder, default
resolution, engine) and **Storage** (*Stockage*: space breakdown, largest downloads, cache, history).

### Subscriptions and saved videos

<img src="docs/screenshots/en/subscriptions.jpg" alt="My subscriptions tab: channels sorted into categories, channels to discover and the latest videos">

- **Subscriptions**: from a video's detail page or by right-clicking a card, subscribe to its
  channel. The **My subscriptions** tab brings together your channels (a click opens
  their page, a right-click unsubscribes) and their latest videos sorted by date, with an **Unwatched**
  filter; the home screen keeps a row of them. No YouTube account is needed: the list stays
  on your Mac.
- **Subscription categories**: sort your channels into categories (right-click a channel →
  **Move to**, *Ranger dans*; `+` button to create one). Categories filter the tab and group the
  channels in the left-hand menu. With Claude's suggestions enabled, **Sort with Claude** (*Ranger avec
  Claude*) files all the uncategorized channels at once (or all of them, if there are no categories
  yet), with a button to undo.
- **Channels to discover** (with Claude's suggestions enabled): on a channel's page, the
  **Similar channels** button suggests related channels; the **My subscriptions**
  tab suggests some based on the ones you follow. Every suggested name is checked on YouTube before
  being displayed.
- **Watch later**: the bookmark on the detail page, or a right-click on a card, sets a video
  aside. It appears in a dedicated row on the home screen.

### Mini player

The button to the left of full screen detaches the video into a small floating window that stays
on top of the others. The main window is then free again for browsing the app. On hover,
the small window shows a clickable progress bar, play and pause, ten-second
skips, return to the player and close; subtitles stay displayed in it. It can be moved,
resized while keeping its aspect ratio, and remembers its position. The next episode, or another video
started from the app, continues in that same small window.

### Hover preview and disk space

- **Preview**: when you hover over the progress bar, a thumbnail shows the picture at that point.
  For a file, it is taken from the file; when streaming, it comes from the thumbnail sheets
  that YouTube provides with the video.
- **Disk space** (in the settings): the room taken up by your downloads, sorted by size,
  with the option to move videos watched to the end to the Trash, and to clear the cache. Your movies and shows
  are listed there for information only: Lumio never deletes them.

### Suggestions by Claude (optional)

<img src="docs/screenshots/en/ask.jpg" alt="The Ask the video panel: a question, Claude's answer and the moments to jump to">

<img src="docs/screenshots/en/foryou.jpg" alt="Home with the “For you” rows suggested by Claude, each with the reason it is suggested">

Lumio can ask [Claude](https://www.anthropic.com/claude) for three “For you” rows: two that
build on your tastes, and one discovery. Each row says why it is being suggested to you.

Suggestions are **off by default**. To turn them on, open **Settings → Home → Suggestions by Claude**,
paste an Anthropic API key (create one at [console.anthropic.com](https://console.anthropic.com)) and
flip the switch.

- **What is sent to Anthropic's API**: the titles and channels from your library and your
  watch history (30 at most), your progress in each video and your recent searches. Nothing else, and nothing as long as the
  feature is turned off.
- **The key** is stored in the macOS Keychain. After a rebuild, macOS may ask again for
  permission to access it, because the app's local signature changes.
- **The cost** is billed to your key. Lumio only calls the API again if the list of your videos or your searches has changed,
  at most once an hour, or when you click **Refresh suggestions**.
- Claude suggests searches, not videos: yt-dlp then fills each row.
- **Natural-language search**: type what you are looking for (“a documentary about space under
  30 minutes, in French”) then click the sparkle in the search field, or
  **Ask Claude** above the results. Claude turns it into keywords and duration and
  date filters, shown above the results. Language is not a filter: it only steers the
  keywords. Only the sentence you typed is sent, and only when you ask for it.
- **Ask the video**: during playback, the sparkle in the controls opens a field where you can ask a
  question (“when does he talk about the price?”). Claude first suggests a few questions specific to
  the video, then answers from the original-language subtitles and points to the passages to jump
  to; `↑` `↓` select, `Return` confirms. The video's subtitles are sent when the panel
  opens (for the suggested questions), then with each question asked. Without subtitles, the
  feature is not offered.
- **Sorting subscriptions**: **Sort with Claude** sends the names of the channels you follow, a few
  recent titles from each and the names of your categories, only when you click.
- **Channels to discover**: to suggest channels, Lumio sends the name of the open channel, the
  titles of its recent videos, the names of your subscriptions (60 at most) and a few recent titles from each. The suggestions are cached: Claude is only called again
  on request, or at most once a day when your subscriptions have changed.

### Movies and shows already on your disk

The **Movies and shows** tab presents the videos you already own, organized the way
a streaming service would: one page per show, its seasons, the list of episodes with thumbnail, duration and
progress, a **Resume** button and the next episode in the player. Each show and each
movie opens in a detail page: banner, play button, synopsis, genres, seasons and episodes.

- **Scanning**: Lumio goes through the Downloads and Movies folders, plus any you add in
  the settings. It recognizes episodes from their name (`S01E02`, `1x02`, a “Season 1” or “Saison 1” folder…),
  groups duplicates and ignores personal videos (photos, screen captures).
- **Read-only**: your files are never moved, renamed or deleted.
- **MKV playback**: macOS does not play this format. Lumio therefore copies the episode into a
  playable temporary file, without re-encoding the video, which takes one to two seconds. Along the way, every
  frame is snapped to the exact grid of its frame rate: an MKV timestamps to the millisecond, which
  would otherwise make playback slightly jerky. The last two
  copies are kept in the cache, the others are erased.
- **On the home screen**: a “Resume your movies and shows” row restarts the episode in progress with one click.
- **In the player**: a panel lists the show's episodes and lets you switch without leaving
  playback; at the end of an episode, the next one starts after a countdown you can cancel
  (it can be turned off in the settings).
- **Audio tracks and subtitles**: the player offers the file's languages (original version,
  French version…) and its text subtitles. Image-based subtitles (PGS, VobSub) are not
  supported.
- **Thumbnails**: they are taken from the files themselves, or from the poster they contain.
- **Descriptions by Claude** (with your API key): Claude writes the synopsis and
  genres of each title. Unlike the suggestions, this option is **active as soon as a key is
  saved**: the titles are sent on the first scan, with no further click. Only the title, the year and the type (movie or show) are sent to Anthropic's
  API, never file names or paths. Each description is cached: a title
  is only requested once. The summaries are written from memory by the model and may contain
  errors; if it does not recognize a title, the description stays empty rather than made up. The option can be
  turned off in the settings.

- **Posters and episode summaries (TMDB)**, optional: paste a free key from
  [themoviedb.org](https://www.themoviedb.org) into **Settings → Posters**. Only the title and the year
  of each movie or show are sent to TMDB. A poster is only kept if the title matches exactly
  and the year agrees; otherwise Lumio keeps the thumbnail taken from the file. If a title is not
  found, or is misidentified, the **Choose poster** link on its detail page opens a free search where
  you pick the right one yourself; that choice is never second-guessed afterwards. Episode summaries are
  only applied if the TMDB season covers the episode numbers present on the disk.

On first access, macOS asks you to allow Lumio to read the Downloads folder.

## Installation

The [manual](https://dgadacha.github.io/lumio/) (in French) covers installation step by step, updating and
common problems. In short:

### Requirements

- macOS 14 or later;
- Xcode or the Command Line Tools, to compile;
- [Homebrew](https://brew.sh), for the tools yt-dlp needs.

```bash
brew install ffmpeg deno python
```

`ffmpeg` merges video and audio, `deno` is the JavaScript engine yt-dlp needs
for YouTube, and `python` is used to install the engine.

### Building

```bash
git clone https://github.com/dgadacha/lumio.git
```

```bash
cd lumio && ./scripts/build-app.sh --install
```

The script compiles, assembles `build/Lumio.app`, signs it locally, then copies it into
`/Applications`. Without `--install`, the app stays in `build/`.

### First launch

On first launch, Lumio installs its own copy of yt-dlp in an isolated Python
environment, without changing anything else on the system. It is then **updated automatically**:
once a day, when no download is in progress, Lumio checks for and installs the latest
version. Downloads started during an update wait a few seconds.

> YouTube changes often, and an engine a few months old gets rejected. Automatic updates
> can be turned off in **Settings → Download engine**, where a
> button also lets you force one.

### On Linux (Ubuntu and Debian)

A Linux version, built with GTK 4 and the mpv player, lives in the [`linux/`](linux/) folder. For now
it covers the core of Lumio: home screen in rows, search, detail page with download
options, streaming, library and download queue. It requires Ubuntu 24.04 or
Debian 13, or later.

```bash
sudo apt install git dpkg-dev
```

```bash
git clone https://github.com/dgadacha/lumio.git
```

```bash
cd lumio/linux && ./build-deb.sh --install
```

The script builds a `.deb` package and hands it to `apt`, which installs its dependencies (GTK 4,
libadwaita, mpv, ffmpeg, Python). The [Lumio on Linux](https://dgadacha.github.io/lumio/wiki/linux/)
page of the manual (in French) details what gets installed, what is still missing compared with the Mac, and what has been
tested.

## Where the data lives

| What | Where |
|---|---|
| Videos, thumbnails and `.vtt` subtitles | `~/Movies/Lumio/` (can be changed in the settings) |
| Library index, history and playback positions, queue, descriptions written by Claude | `~/Library/Application Support/Lumio/` |
| Temporary MKV copies, thumbnails and extracted subtitles | `~/Library/Caches/Lumio/` |
| Private copy of yt-dlp | `~/Library/Application Support/Lumio/engine/` |

Deleting a title from the library moves its folder to the Trash.

## Under the hood

Lumio is a native SwiftUI app, with no external Swift dependencies. It launches `yt-dlp` as a
process and reads its output: JSON for search and formats, progress lines
for downloads.

| File | Role |
|---|---|
| `Engine.swift` | yt-dlp calls (search, formats, engine updates) and WebVTT subtitle parsing |
| `Models.swift` | Models, and translation of options into yt-dlp arguments |
| `Claude.swift` | Calls to the Claude API (suggestions, movie and show descriptions) and key storage in the Keychain |
| `Stores.swift` | Library, download queue, app state |
| `Lang.swift` | Interface language (French or English, following the Mac) and the `L()` lookup into `Resources/en.lproj` |
| `Categories.swift` | Category catalog (themes and channels), the tab and a category's page |
| `Browse.swift` | Home screen, rows, search, library, downloads |
| `Detail.swift` | A video's detail page and download options |
| `MediaParser.swift` | Sorting files into shows, seasons, episodes and movies, based on their name |
| `Remote.swift` | Remote control: local HTTP server, token, closed list of commands |
| `RemotePage.swift` | The page served to the phone (styles, icons and script in a single file) |
| `RemotePanel.swift` | The app's Remote panel: QR code, address, activation |
| `Sidebar.swift` | Collapsible sidebar: the app's pages and followed channels |
| `SubscriptionsView.swift` | My subscriptions tab: followed channels and the feed of their videos |
| `Collections.swift` | The user's lists: videos to watch later, queue, followed channels and their feed |
| `Queue.swift` | Queue panel |
| `Artwork.swift` | Posters, backdrops and episode summaries via the TMDB API, key in the Keychain |
| `LocalMedia.swift` | Folder scanning, preparation for playback (ffmpeg), thumbnails, positions, description cache |
| `LocalViews.swift` | Movies and shows tab, detail page for a show or a movie |
| `Player.swift` | Player, for a local file as well as a stream |
| `PlayerInfo.swift` | The player's info bar and pause screen |
| `Navigation.swift` | Page history, scroll memory, key routing, keyboard navigation between cards, messages with undo, loading skeletons |
| `Palette.swift` | Command palette |
| `Preview.swift` | Video preview when hovering over a card |
| `Smart.swift` | Natural-language search and questions to the video, via Claude |
| `Discover.swift` | Similar channels and channels to discover, suggested by Claude and checked on YouTube |
| `Sponsors.swift` | Segments to skip in a video (sponsors, intros, credits) |
| `Titles.swift` | Original video titles, instead of YouTube's translations |
| `Settings.swift` | Settings |
| `Debug.swift` | Test driver, inactive without the `LUMIO_DEBUG` variable; it can measure the frame rate actually displayed. With `LUMIO_DEMO_DIR`, it starts from an empty data folder, for screenshots |

Three precautions keep playback smooth:

- The video has only one output at a time. The main player disconnects when the mini player's
  small window takes over, and vice versa.
- The app's top bar (and the sidebar) is made invisible while the player fills the window. Left
  active underneath, it prevented macOS from refreshing the video at its own frame rate in full screen, and
  the picture stuttered (about 20 frames per second instead of 25).
- Nothing animates continuously under the player: loading skeletons freeze, and the palette
  and the hover preview only exist while they are in use.

The icon is drawn by `scripts/make-icon.swift`.

## Known limitations

- **Streaming tops out at 1080p.** Above that, YouTube only serves VP9, which macOS does not play:
  for 4K, download. The stream link expires after a few hours; just reopen
  the video.
- **VP9 does not play in the app.** macOS does not decode it in that container; those
  files open in your default player (VLC, IINA). The detail page says so before
  you download. AV1 requires a chip that decodes it in hardware.
- **Subtitles can be refused.** YouTube rate-limits them, especially
  automatic translations. Lumio retries twice, then tells you which tracks are missing.
- **The home screen relies on searches.** YouTube no longer exposes a “trending” feed
  without an account.
- **The app is not notarized.** It is signed locally: build it on the Mac where you
  use it.

## Responsible use

Lumio is a personal tool. Only download content you hold the rights to,
that is under a free license, or whose rights holder allows copying, and comply with
YouTube's terms of service. Lumio is not affiliated with YouTube or Google.

## License

Lumio's code is distributed under the [MIT license](LICENSE). yt-dlp and FFmpeg, which Lumio calls
without bundling them, remain subject to their own licenses.

## Credits

- Posters, backdrops and episode summaries: [TMDB](https://www.themoviedb.org).
  This product uses the TMDB API but is not endorsed or certified by TMDB.
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [FFmpeg](https://ffmpeg.org) do the heavy lifting.
- Segments to skip: data from [SponsorBlock](https://sponsor.ajay.app), licensed under
  [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).
- Some screenshots show films and videos from [Blender Studio](https://studio.blender.org),
  including *CHARGE*, © Blender Foundation, released under a Creative Commons Attribution license.
- The other screenshots show videos from various YouTube channels; titles and thumbnails belong to
  their creators.
