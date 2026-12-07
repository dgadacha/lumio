#!/bin/sh
# Construit le paquet build/lumio_<version>_all.deb.
#   ./build-deb.sh             construit le paquet
#   ./build-deb.sh --install   le construit, puis l'installe avec apt (demande le mot de passe)
# Il faut dpkg-deb (présent sur Ubuntu et Debian) ; fakeroot est utilisé s'il est là.
set -eu
cd "$(dirname "$0")"

version="$(sed -n 's/^__version__ = "\(.*\)"/\1/p' lumio/__init__.py)"
stage="build/deb"
package="build/lumio_${version}_all.deb"
rm -rf "$stage"
mkdir -p "$stage/DEBIAN" "$stage/usr/bin" "$stage/usr/share/lumio/lumio/ui" \
         "$stage/usr/share/applications" "$stage/usr/share/metainfo" "$stage/usr/share/doc/lumio"

cp lumio/*.py "$stage/usr/share/lumio/lumio/"
cp lumio/ui/*.py lumio/ui/style.css "$stage/usr/share/lumio/lumio/ui/"
cp data/io.github.dgadacha.Lumio.desktop "$stage/usr/share/applications/"
cp data/io.github.dgadacha.Lumio.metainfo.xml "$stage/usr/share/metainfo/"
for size in 48 64 128 256; do
    icons="$stage/usr/share/icons/hicolor/${size}x${size}/apps"
    mkdir -p "$icons"
    cp "data/icons/$size/io.github.dgadacha.Lumio.png" "$icons/"
done

cat > "$stage/usr/bin/lumio" <<'LAUNCHER'
#!/bin/sh
# Le Python du système, et lui seul : c'est lui qui a GTK (python3-gi) et mpv (python3-mpv).
PYTHONPATH=/usr/share/lumio exec /usr/bin/python3 -m lumio "$@"
LAUNCHER
chmod 755 "$stage/usr/bin/lumio"

cat > "$stage/usr/share/doc/lumio/copyright" <<'COPYRIGHT'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: Lumio
Source: https://github.com/dgadacha/lumio

Files: *
Copyright: les auteurs de Lumio
License: Expat
 Le texte complet de la licence MIT est dans le fichier LICENSE du dépôt :
 https://github.com/dgadacha/lumio/blob/main/LICENSE
COPYRIGHT

installed_size="$(du -sk "$stage/usr" | cut -f1)"
cat > "$stage/DEBIAN/control" <<CONTROL
Package: lumio
Version: $version
Architecture: all
Maintainer: Lumio <noreply@github.com>
Section: video
Priority: optional
Installed-Size: $installed_size
Depends: python3 (>= 3.11), python3-venv, python3-gi, python3-gi-cairo, gir1.2-gtk-4.0 (>= 4.12), gir1.2-adw-1 (>= 1.5), gir1.2-graphene-1.0, python3-mpv, libmpv2, ffmpeg, ca-certificates, adwaita-icon-theme, librsvg2-common
Recommends: webp-pixbuf-loader
Homepage: https://github.com/dgadacha/lumio
Description: client YouTube local, pensé comme une plateforme de streaming
 Lumio présente YouTube en rangées, lit les vidéos en streaming et les
 télécharge dans le format de votre choix pour les regarder hors ligne.
 .
 L'interface est en GTK 4, le lecteur est mpv et le moteur est yt-dlp,
 dont Lumio installe sa propre copie à jour au premier lancement.
CONTROL

find "$stage" -type d -exec chmod 755 {} +
find "$stage/usr/share" -type f -exec chmod 644 {} +
if command -v fakeroot >/dev/null 2>&1; then
    fakeroot dpkg-deb --build "$stage" "$package" >/dev/null
else
    dpkg-deb --root-owner-group --build "$stage" "$package" >/dev/null
fi
rm -rf "$stage"
echo "Paquet construit : $(pwd)/$package"

if [ "${1:-}" = "--install" ]; then
    # --reinstall : une reconstruction garde le même numéro de version, apt doit quand même l'installer.
    sudo apt install -y --reinstall "./$package"
fi
