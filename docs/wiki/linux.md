# Lumio on Linux (Ubuntu and Debian)

[Home](../index.md) › Getting started

Lumio also exists for Linux. It is not the Mac app recompiled: it is a second
application, written for the Linux desktop, that uses the same engine (yt-dlp), the same download
options and the same presentation. Its code is in the repository's `linux/` folder.

![A video's detail page in Lumio for Linux: available formats, resolution, codec. The Linux interface shown is in French.](../screenshots/linux-fiche.jpg)

!!! note "A first version"
    This version covers the core of Lumio. Subscriptions, the “Up next” queue, movies
    and shows on your disk, TV mode and the remote on your phone are not there yet:
    see [What is not there yet](#what-is-not-there-yet).

!!! note "The interface is in French only"
    The Linux app has not been translated: its interface is in French, whatever the system
    language. On this page, the labels you will see on screen are quoted in French, followed by
    their meaning in English.

## What you need

- **Ubuntu 24.04 LTS** or later, or **Debian 13** or later. Older versions
  do not have the required libraries (GTK 4.12, libadwaita 1.5).
- A connection on first launch: Lumio installs its own copy of yt-dlp then.

The package contains only Python: the same `.deb` file installs on a PC (amd64) as well as
on an ARM machine (arm64).

## Installation

<ol class="lu-steps" markdown>
<li markdown>
**Install what you need to get the source code and build the package.**

```bash
sudo apt install git dpkg-dev
```
</li>
<li markdown>
**Get the source code.**

```bash
git clone https://github.com/dgadacha/lumio.git
```
</li>
<li markdown>
**Build the package and install it.**

```bash
cd lumio/linux && ./build-deb.sh --install
```

The script assembles `build/lumio_0.1.0_all.deb`, then hands it to `apt`, which installs along with it
everything Lumio needs. Without `--install`, the package stays in `build/`; you then install it
with `sudo apt install ./build/lumio_0.1.0_all.deb`.
</li>
<li markdown>
**Launch Lumio** from the applications menu, or with the `lumio` command.
</li>
</ol>

### What the package installs along with it

`apt` takes care of it; the list is here so you know what ends up on the machine.

| Package | Role |
|---|---|
| `python3`, `python3-gi`, `python3-gi-cairo` | The app's language and its binding to GTK |
| `gir1.2-gtk-4.0`, `gir1.2-adw-1`, `gir1.2-graphene-1.0` | The interface: GTK 4 and libadwaita |
| `libmpv2`, `python3-mpv` | The video player, mpv |
| `ffmpeg` | Merges the video and audio of downloads |
| `python3-venv` | The isolated environment where Lumio keeps its yt-dlp |
| `adwaita-icon-theme`, `librsvg2-common` | The interface's icons |
| `ca-certificates` | Secure connections |

To try it without installing anything, install these packages yourself then launch the app from the
source code:

```bash
sudo apt install python3-gi python3-gi-cairo gir1.2-gtk-4.0 gir1.2-adw-1 gir1.2-graphene-1.0 libmpv2 python3-mpv python3-venv ffmpeg adwaita-icon-theme librsvg2-common
```

```bash
./lumio.sh
```

## First launch

Lumio installs its copy of yt-dlp in `~/.local/share/lumio/engine/`, along with the JavaScript engine
yt-dlp needs for YouTube (deno, which is not in the Ubuntu and Debian repositories). A banner
announces it on the home screen; allow a minute. Nothing else is changed on the system.

The engine is then **updated once a day**, at launch or while the app is
open, when no download is in progress.
The switch and the “Mettre à jour” (Update) button are in **Réglages → Moteur de téléchargement**
(Settings → Download engine).

## What this version does

- **Home screen in rows**, with a featured video and a “Reprendre la lecture” (Continue watching) row.
  Rows are edited in the Settings: one “Title | search” line per row.
- **Search** by keyword, or by pasting the link to a video, a playlist or a channel.
- **A video's detail page** with the formats actually offered: video or audio only, resolution,
  codec (H.264, AV1, VP9), audio format (M4A, MP3, Opus, FLAC), dubbed track, subtitles,
  chapters, removal of sponsored segments.
- **Streaming** that picks up where you left off, choice of resolution,
  subtitles loaded on demand, audio track, speed.
- **Library**: what is downloaded plays without a connection. A right-click on a card
  opens the folder or moves the title to the trash.
- **Downloads**: progress, speed, time remaining, cancellation, two at a time.

Because the player is mpv, two of the Mac's limitations disappear: **streaming is not capped at
1080p** (set the cap in **Réglages → Lecture** (Settings → Playback), up to 4K), and **VP9 and
AV1 files play in the app**.

### Player shortcuts

| Key | Action |
|---|---|
| ++space++ or ++k++ | Play / pause |
| ++left++ ++right++ or ++j++ ++l++ | Skip back / forward 10 seconds |
| ++up++ ++down++, scroll wheel | Volume |
| ++m++ | Mute or unmute |
| ++f++, double-click | Full screen |
| ++1++ to ++9++, ++0++ | Jump to 10–90% of the video, or back to the start |
| ++esc++ | Leave full screen, then the player |

In the rest of the app: ++ctrl+f++ puts the cursor in the search field, ++esc++ or ++alt+left++
closes a detail page, ++ctrl+q++ quits.

## What is not there yet

Compared with the macOS version, the following are missing: subscriptions and “Watch later”, the
“Up next” queue, the Categories tab and channel pages, movies and shows on your
disk, TV mode, the remote on your phone, the command palette, the mini player,
the hover preview, autoplay of the next video, and the Claude and TMDB options.

## Where the data lives

| What | Where |
|---|---|
| Videos, thumbnails and `.vtt` subtitles | `Lumio/` in your Videos folder (can be changed in the settings) |
| Library index, history and playback positions, settings | `~/.local/share/lumio/` |
| Private copy of yt-dlp | `~/.local/share/lumio/engine/` |
| Cached thumbnails, home screen kept for six hours | `~/.cache/lumio/` |

## Updating or uninstalling

To update, pull the source code and rebuild:

```bash
cd lumio && git pull && cd linux && ./build-deb.sh --install
```

To uninstall:

```bash
sudo apt remove lumio
```

Your videos and your data stay in place. To erase them as well, delete the folders in the
table above.

## Common problems

### “Le moteur n'a pas pu être installé” (The engine could not be installed)

Check the connection, then try again from **Réglages → Moteur de téléchargement → Mettre à
jour** (Settings → Download engine → Update). If the message mentions `python3-venv`, install it:

```bash
sudo apt install python3-venv
```

### The home screen stays empty, or a video is refused

YouTube changes often. Update the engine from the Settings, then try again.

### “Sign in to confirm you're not a bot”

YouTube limits connections that send it many requests in a short time. The block
lifts by itself, usually within a few hours: try again later.

### Black or jerky picture in the player

The player draws with OpenGL. Update the graphics driver; in a virtual machine,
enable 3D acceleration. As a last resort, lower the maximum streaming quality in the
Settings.

### Some thumbnails stay gray

A few YouTube thumbnails are in WebP format. The package that reads them is installed with Lumio,
unless you have disabled recommended packages:

```bash
sudo apt install webp-pixbuf-loader
```

## What has been verified

This version was built and tried in **Debian 13**, **Ubuntu 24.04** and
**Ubuntu 26.04** containers, on an ARM processor, with a virtual display and software rendering. The package is
built, installed by `apt` in a clean image, then the app is driven end to end: engine installation, home screen, search, detail page, streaming, video and
audio download, playback from the library, subtitles, change of resolution, real clicks and
real key presses. The `linux/tools/verify.sh` script replays these tests.

It has **not** been tried on a real desktop: neither on a PC (amd64), nor under Wayland, nor with
a graphics card, a sound output or a window manager (so not full screen, nor
choosing a folder in the Settings). AV1 playback has not been tried either. If something is off on your machine,
[open an issue](https://github.com/dgadacha/lumio/issues).
