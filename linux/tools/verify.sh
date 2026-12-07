#!/bin/sh
# Vérifie le portage dans un conteneur : construction du .deb, installation avec apt, tests,
# puis deux parcours réels de l'app sous un écran virtuel (Xvfb, rendu logiciel).
#   linux/tools/verify.sh debian:13        (ou ubuntu:24.04, ubuntu:26.04)
# Seul le dossier linux/ est monté dans le conteneur. Le journal, les captures et le paquet vont
# dans linux/build/essai-<distribution>/. Le script échoue si un test ou un parcours échoue.
set -eu
base="${1:-ubuntu:24.04}"
here="$(cd "$(dirname "$0")/.." && pwd)"
name="$(echo "$base" | tr -d ':.')"
tag="lumio-essai-$name"
out="$here/build/essai-$name"
scripts="${LUMIO_ESSAI_SCRIPT:-smoke.txt gestes.txt}"
rm -rf "$out"
mkdir -p "$out"
if [ -n "${LUMIO_ESSAI_IMAGE:-}" ]; then
    tag="$LUMIO_ESSAI_IMAGE"   # image déjà prête, pour répéter un essai sans tout retélécharger
else
    docker build -q --build-arg "BASE=$base" -t "$tag" "$here/tools" >/dev/null
fi
docker run --rm -e "SCRIPTS=$scripts" -v "$here:/src:ro" -v "$out:/out" "$tag" sh -eu -c '
  cp -r /src /work && cd /work && rm -rf build
  echo "== Construction du paquet"
  ./build-deb.sh
  cp build/*.deb /out/
  echo "== Installation avec apt"
  apt-get update -qq
  apt-get install -y -qq --no-install-recommends ./build/*.deb >/dev/null \
    || { apt-get update -qq; apt-get install -y -qq --no-install-recommends ./build/*.deb >/dev/null; }
  dpkg -s lumio | grep -E "^(Status|Version)"
  echo "== Tests de la couche logique"
  python3 -m unittest discover -s tests 2>&1 | tail -3
  export LIBGL_ALWAYS_SOFTWARE=1 GTK_A11Y=none LANG=C.UTF-8
  for script in $SCRIPTS; do
    echo "== Parcours : $script"
    # Chaque parcours part d une bibliothèque vide ; le moteur déjà installé est gardé.
    rm -f /root/.local/share/lumio/*.json; rm -rf /root/Videos/Lumio
    cd / && LUMIO_DEBUG=/work/tools/$script xvfb-run -a -s "-screen 0 1440x900x24" dbus-run-session lumio 2>&1 \
      | grep -E "debug|state|Traceback|Error|File |lumio :" || true
  done
' 2>&1 | tee "$out/journal.txt"

# Le verdict se lit dans le journal : tests passés, et chaque parcours allé jusqu à « quit ».
wanted="$(echo "$scripts" | wc -w | tr -d ' ')"
reached="$(grep -c "^\[debug\] ok quit" "$out/journal.txt" || true)"
if grep -q "ÉCHEC\|Traceback" "$out/journal.txt" || ! grep -q "^OK" "$out/journal.txt" || [ "$reached" != "$wanted" ]; then
    echo "ÉCHEC sur $base : voir $out/journal.txt" >&2
    exit 1
fi
# Une lecture qui avance ne prouve pas une image : les captures du lecteur ne doivent pas être noires.
for shot in "$out"/4-lecteur.png "$out"/8-lecture-locale.png; do
    [ -f "$shot" ] || continue
    docker run --rm -v "$out:/out:ro" "$tag" sh -c "convert /out/$(basename "$shot") -crop 1000x500+180+150 -colorspace Gray -format '%[fx:mean*100]' info:" > "$out/.mean"
    if [ "$(cut -d. -f1 "$out/.mean")" -lt 8 ]; then
        echo "ÉCHEC sur $base : $(basename "$shot") est noire (luminosité $(cat "$out/.mean") %)" >&2
        exit 1
    fi
    echo "Image du lecteur présente dans $(basename "$shot") (luminosité moyenne $(cut -c1-4 "$out/.mean") %)"
done
rm -f "$out/.mean"
echo "RÉUSSI sur $base — journal, captures et paquet : $out"
