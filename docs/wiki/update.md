# Updating or uninstalling

[Home](../index.md) › Getting started

## Updating Lumio

Quit Lumio, then, in the source folder:

```bash
git pull
```

```bash
./scripts/build-app.sh --install
```

Your data (library, history, subscriptions, settings) is kept: it is not stored inside
the app.

!!! note "The engine updates itself"
    yt-dlp does not need any of this: Lumio installs its latest version once
    a day. If videos no longer load, see
    [Common problems](troubleshooting.md) first.

## Uninstalling

Move `/Applications/Lumio.app` to the Trash. To remove the data as well:

| Delete | Contents |
|---|---|
| `~/Library/Application Support/Lumio/` | Library, history, subscriptions, queue, engine |
| `~/Library/Caches/Lumio/` | Cache |
| `~/Movies/Lumio/` | Your downloaded videos. Leave it if you want to keep them. |

Any keys you saved (Claude, TMDB) are in the macOS Keychain: delete them
from Lumio's Settings before uninstalling, or from the Keychain Access app.

The movies and shows on your disk are never touched by Lumio, neither in use nor when
uninstalling.
