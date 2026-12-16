# Common problems

[Home](../index.md) › Help

## Videos no longer load, or search fails

YouTube has probably changed, and the engine needs updating. Open **Settings → Downloads →
Download engine** and click **Update**. Also check that `ffmpeg` and `deno` are still
installed:

```bash
brew install ffmpeg deno python
```

## The home screen stays empty on first launch

Lumio installs its engine first: wait a minute. If a warning banner about the engine stays at the
top of the home screen, check that `python` is installed with Homebrew, then relaunch the app.

## “Lumio is damaged” or the app refuses to open

The app is signed locally: it has to be built on the Mac it runs on. Rebuild it with
`./scripts/build-app.sh --install` rather than copying an app that came from elsewhere.

## Streaming does not go above 1080p

Above that, YouTube only serves VP9, which macOS does not play when streaming. For 4K, download the
video.

## A downloaded video opens in another player

It is in VP9: macOS does not decode it in that container, and Lumio hands it to your default
player. The detail page says so before you download; choose H.264 or AV1 to play it in the app. AV1
requires a chip that decodes it in hardware.

## Subtitles are missing

YouTube rate-limits them, especially automatic translations. Lumio retries twice, then tells you
which tracks are missing. Try again later.

## The phone does not open the remote

- The phone and the Mac must be on the **same Wi-Fi network**.
- Some networks (guest networks, hotels) isolate devices from one another: the remote does not work
  there.
- If the macOS firewall asks whether to allow Lumio to receive connections, accept.
- After **New link**, scan the QR code again.

## Lumio shows up in French, or in English

The interface follows the Mac's language: French if the Mac is in French, English otherwise. To
choose for yourself, open **System Settings → General → Language & Region → Applications**, add
Lumio and pick its language.

## macOS asks for Keychain access again

This is normal after a rebuild: the app's local signature has changed. Accept, or choose
“Always Allow”.
