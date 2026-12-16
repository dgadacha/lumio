# First steps

[Home](../index.md) › Getting started

## The home screen

The home screen puts one video in the **featured** spot, followed by rows by theme. The app's pages
are in the sidebar; the button at the top of the sidebar collapses it into a column of icons.

![Lumio's home screen: featured banner, followed channels in the sidebar and rows of videos](../screenshots/en/home.jpg)

Rows are edited in **Settings → Home → Home rows**: one row per line,
in the form `Title | search`, where the search can be a link to a channel or a playlist.

## Searching

The field at the top right accepts keywords, or a link to a video, a playlist or a
channel. ++cmd+f++ or ++slash++ puts the cursor in it; ++cmd+k++ opens the command palette, which
takes you to a page, a followed channel or a video you have already come across.

## Watching or downloading

Clicking a card opens its **detail page**.

![A video's detail page with its download options](../screenshots/en/detail.jpg)

- **Watch** starts playback right away, streamed, at up to 1080p. Lumio remembers where you
  left off.
- Under **Download**, choose the type (video or audio only), the resolution, the codec, the audio
  track and the subtitles, then start the download. The video joins **My library** and
  plays without a connection.
- At the top right of the detail page, the **bookmark** sets the video aside (“Watch later”) and the
  button next to it adds it to the [queue](queue.md).

## Following a channel

The **Follow** button on the detail page, or a right-click on a card, follows a channel. The
**My subscriptions** tab brings together your channels and their latest videos, sorted by date. No
YouTube account is needed: the list stays on your Mac.

![My subscriptions tab: channels sorted into categories, channels to discover and the latest videos](../screenshots/en/subscriptions.jpg)

To keep things tidy, sort your channels into **categories**: the **+** button creates one, and a
right-click on a channel (**Move to**) puts it there. Categories filter the tab and group the
channels in the sidebar. With Claude's suggestions enabled, **Sort with Claude** files
all the uncategorized channels at once (or all of them, if there are no categories yet); the message
that appears lets you undo. The names of the channels you follow, a few recent titles from each and
the names of your categories are then sent, only when you click.

With Claude's suggestions enabled (**Settings → Home**), Lumio also suggests channels:
the **Similar channels** button on a channel's page, and the **Channels to discover** row at the top
of your subscriptions. Only the names of the open channel and of your subscriptions, with the titles of their recent videos, are sent.

Two more uses of Claude, always on request:

- **Natural-language search**: type a sentence (“a documentary about space under
  30 minutes”) and click the sparkle in the search field, or **Ask Claude** above
  the results. Claude turns it into keywords and duration and date filters. Only the sentence you
  typed is sent, and only when you ask for it.
- **Ask the video**: during playback, the sparkle in the controls lets you ask a question.
  When the panel opens, Claude suggests a few questions specific to the video, and an example in
  the field; it answers from the original-language subtitles and points to the passages to jump
  to. The video's subtitles are sent when the panel opens, then with each question.
  Without subtitles, the feature is not offered.

![The Ask the video panel: a question, Claude's answer and the moments to jump to](../screenshots/en/ask.jpg)

Finally, on the home screen, Claude can suggest three **“For you”** rows based on what you
watch, each with its reason. They are off by default: paste your Anthropic API key
into **Settings → Home → Suggestions by Claude** and flip the switch. What is then sent: the
titles and channels from your library and your watch history (30 at most), your
progress in each video and your recent searches; nothing as long as the feature is turned off.
Usage is billed to your key.

![Home with the “For you” rows suggested by Claude, each with the reason it is suggested](../screenshots/en/foryou.jpg)

## In the player

Move the pointer to show the controls.

![The player: controls, chapter markers and the subtitles panel](../screenshots/en/player.jpg)

After a moment on pause, the video introduces itself: title, channel, time remaining, and the
video up next.

- **Original language**: a YouTube video always starts in the language it was shot in,
  never in an automatic dub. Dubs remain available in the tracks menu.
- **Sponsors skipped automatically**: sponsored segments, self-promotion, subscription reminders,
  intros and end credits flagged by the community are skipped during playback, streamed
  or offline. A **Go back** button (or ++enter++) takes you back to the segment if you wanted
  to see it; while it is playing, the same button offers to skip it (**Skip sponsor**,
  **Skip intro**…). Lumio only transmits the beginning of a hash of the video's identifier:
  the service cannot know which one you are watching. This is set in **Settings → Playback**
  (**Skip sponsors**, **Also skip intros and end credits**).

The player's keys are listed in the [keyboard shortcuts](shortcuts.md).

Next: [The queue](queue.md).
