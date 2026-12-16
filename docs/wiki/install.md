# Installing Lumio

[Home](../index.md) › Getting started

Lumio is built from its source code, on the Mac where you use it. Allow about ten minutes the
first time, most of it spent downloading.

## What you need

- A Mac running **macOS 14 Sonoma** or later.
- **Xcode**, or just its Command Line Tools.
- **[Homebrew](https://brew.sh)**, for three tools Lumio's engine needs.

!!! note "Why build it yourself?"
    The app is not notarized by Apple: it is signed locally, at build time.
    A copy built on another Mac would be blocked at launch.

## Installation

<ol class="lu-steps" markdown>
<li markdown>
**Install the build tools**, if you have not already. A macOS window offers to download
them.

```bash
xcode-select --install
```
</li>
<li markdown>
**Install the engine's three tools.**

```bash
brew install ffmpeg deno python
```

`ffmpeg` merges video and audio, `deno` is the JavaScript engine yt-dlp needs for
YouTube, and `python` is used to install yt-dlp.
</li>
<li markdown>
**Get the source code.**

```bash
git clone https://github.com/dgadacha/lumio.git
```
</li>
<li markdown>
**Build and install the app.**

```bash
cd lumio && ./scripts/build-app.sh --install
```

The script compiles, assembles `build/Lumio.app`, signs it locally, then copies it into
`/Applications`. Without `--install`, the app stays in `build/`.
</li>
<li markdown>
**Launch Lumio** from the Applications folder, Spotlight or Launchpad.
</li>
</ol>

## On first launch

Lumio installs its own copy of **yt-dlp** in its data folder, without changing anything
else on the system. This takes less than a minute; the home screen then fills up.

![Lumio's home screen once the engine is installed: featured banner and rows of videos](../screenshots/en/home.jpg)

The engine is then **updated automatically**, once a day, when no download is in
progress. YouTube changes often, and an engine a few months old gets rejected: leave this option
on. It is set in **Settings → Downloads → Download engine**, where a button
also lets you force an update.

macOS may ask for two permissions:

- **reading the Downloads folder**, when you open the Movies & shows tab;
- **accessing the Keychain**, if you save a key (Claude or TMDB). After the app is rebuilt,
  macOS may ask again, because the local signature changes.

## Where Lumio keeps its data

| What | Where |
|---|---|
| Downloaded videos, thumbnails, subtitles | `~/Movies/Lumio/` (can be changed in the Settings) |
| Library, history, queue, subscriptions | `~/Library/Application Support/Lumio/` |
| Private copy of yt-dlp | `~/Library/Application Support/Lumio/engine/` |
| Cache (temporary copies, thumbnails) | `~/Library/Caches/Lumio/` |

Next: [First steps](getting-started.md).
