# The five sections of the Settings

[Home](../index.md) › Settings

The Settings open from the bottom of the sidebar. The tabs under the title switch from one
section to another; Lumio remembers the last one you opened.

![Lumio's settings, Playback section](../screenshots/en/settings.jpg)

| Section | What you set there |
|---|---|
| **Playback** | Autoplay what’s next, video preview when hovering over cards, skipping of sponsors, intros and end credits, [TV mode](tv-mode.md), [remote](remote.md) |
| **Home** | Suggestions by Claude (API key, refresh), home rows |
| **Movies & shows** | Scanned folders, TMDB posters and summaries, descriptions written by Claude |
| **Downloads** | Destination folder, default resolution, the yt-dlp engine and its updates |
| **Storage** | Space breakdown, largest downloads, cache, watch history |

## Keys, optional

Lumio works without any key. Two optional services need one, stored in the
macOS Keychain:

- **Claude** (Home section): “For you” rows on the home screen, channels to discover,
  sorting of subscriptions (**Sort with Claude**), natural-language search,
  **Ask the video** and the synopses of your movies and shows. The suggestions are off by
  default; the descriptions of movies and shows, on the other hand, are active as soon as a key is saved
  (they can be turned off in the Movies & shows section). Usage is billed to your key.
- **TMDB** (Movies & shows section): posters and episode summaries. The key is free.

Each section states precisely what is sent to these services; for Claude, the detail for each
feature is also in [First steps](getting-started.md).

## The interface language

Lumio is available in English and French, and follows your Mac's language: French if the Mac is in
French, English otherwise. To force one or the other, open **System Settings → General →
Language & Region → Applications**, add Lumio and pick its language.

## Freeing up space

In **Storage**, the bar at the top shows what Lumio's downloads, your movies and
shows, and the cache take up. You can move videos you have already watched to the Trash, or one specific video, or
clear the cache. Your movies and shows, however, cannot be deleted from here.
