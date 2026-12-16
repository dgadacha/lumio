# Movies and shows on your disk

[Home](../index.md) › Watching

The **Movies & shows** tab presents the videos you already own, organized the way a streaming
service would: one detail page per show or movie, its seasons, its episodes with thumbnail, duration
and progress, and a **Resume** button.

## What Lumio scans

By default, the **Downloads** and **Movies** folders. Add your own in **Settings →
Movies & shows → Scanned folders**.

Lumio recognizes episodes from their name (`S01E02`, `1x02`, a “Season 1” folder…), groups
duplicates and ignores personal videos.

!!! note "Read-only"
    Your files are never moved, renamed or deleted.

## Playback

- **MKV** files are copied into a playable temporary file, without re-encoding: a wait of one to
  two seconds.
- The player offers the file's **audio tracks** and **text subtitles**. Image-based subtitles
  (PGS, VobSub) are not supported.
- At the end of an episode, the next one starts after a countdown you can cancel. If the
  [queue](queue.md) is not empty, it goes first.

## Posters and summaries, optional

- **TMDB**: with a free key from [themoviedb.org](https://www.themoviedb.org), pasted into
  **Settings → Movies & shows**, Lumio shows posters, backdrops and episode
  summaries. Only the title and the year of each movie or show are sent.
- **Claude**: with your API key (**Home** section of the Settings), Claude writes the synopsis and
  the genres. Only the title, the year and the type are sent, never file names. The option
  is active as soon as a key is saved: the titles are sent on the first scan. It can be
  turned off in **Settings → Movies & shows**.
