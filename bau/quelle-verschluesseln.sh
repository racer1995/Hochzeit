#!/usr/bin/env bash
# Verschlüsselt die lesbare Quelle (src/index.html + src/fotos/) für das öffentliche Repo.
# Nutzung: bau/quelle-verschluesseln.sh /pfad/zum/ordner/mit/src
#   (z. B. /mnt/project-files/hochzeit) → schreibt bau/quelle.tar.gz.age
# Verschlüsselt wird mit dem öffentlichen Schlüssel aus bau/empfaenger.txt.
# Entschlüsseln kann nur die GitHub Action (privater Schlüssel im Secret QUELL_SCHLUESSEL).
# Nach dem Push baut und verschlüsselt GitHub die Seite automatisch (.github/workflows/bauen.yml).
set -euo pipefail
hier="$(cd "$(dirname "$0")" && pwd)"
basis="${1:?Bitte den Ordner angeben, in dem src/ liegt}"
[ -f "$basis/src/index.html" ] || { echo "Nicht gefunden: $basis/src/index.html" >&2; exit 1; }
command -v age >/dev/null || { echo "age fehlt (apt-get install age)" >&2; exit 1; }
tar -C "$basis" --sort=name --owner=0 --group=0 --numeric-owner -czf - src/index.html src/fotos \
  | age -R "$hier/empfaenger.txt" -o "$hier/quelle.tar.gz.age"
echo "Fertig: bau/quelle.tar.gz.age ($(du -h "$hier/quelle.tar.gz.age" | cut -f1))"
