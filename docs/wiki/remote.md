# The remote on your phone

[Home](../index.md) › Watching

Your phone controls Lumio, with nothing to install on it: it opens a page served by the app, on
your home network.

![The remote on a phone: current video, directional pad](../screenshots/en/remote.jpg){ .lu-phone }

## Linking it

<ol class="lu-steps" markdown>
<li markdown>
In Lumio, click **Remote** at the bottom of the sidebar (or **Settings → Playback →
Remote on your phone**).
</li>
<li markdown>
Turn it on. Lumio displays a **QR code**.
</li>
<li markdown>
Scan it with the camera of the phone, connected to the **same Wi-Fi network** as the Mac. The page
opens in the browser; add it to your Home Screen to find it again.
</li>
</ol>

The remote is **off by default**.

## What it does

**Remote tab**

- the current video: play and pause, skipping forward and back 10 seconds, position, volume, next
  video, stop;
- a **directional pad** and **OK**, which move through the app exactly like the arrow keys on the
  keyboard: cards, detail pages, episodes, Settings;
- **Back**, the page keys, TV mode, and shortcuts to the app's pages.

**Browse tab**

- a search, whose results start playing on Lumio's screen with one tap;
- your **subscriptions**, your **watch later** videos and the **queue**;
- the **+** button on each video adds it to the [queue](queue.md).

## Security

- Lumio only listens on the **local network** (port 8642, plain HTTP) and only answers
  private-network addresses.
- Every call carries a **secret link** passed along by the QR code.
- The page gives access to neither your files, nor the settings, nor the downloads: only to
  a closed list of commands.
- **New link**, in the panel, revokes the phones already linked.

!!! warning "Keep it to your home network"
    Do not turn the remote on over public or shared Wi-Fi.
