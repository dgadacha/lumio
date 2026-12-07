#!/bin/sh
# Lance Lumio depuis les sources, sans l'installer.
cd "$(dirname "$0")" && exec python3 -m lumio "$@"
