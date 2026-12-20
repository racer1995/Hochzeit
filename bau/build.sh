#!/usr/bin/env bash
# Baut die verschlüsselte Website in ./site
#   Gästeseite:   site/index.html          (ohne ausgeblendete Inhalte)
#   Vorschau:     site/vorschau/index.html (mit allen ausgeblendeten Inhalten, nur per Direktlink, eigenes Passwort)
# Nutzung: PASSWORT='...' VORSCHAU_PASSWORT='...' ./build.sh
#   Fehlt eines der beiden Passwörter, wird nur die andere Seite neu gebaut (die bestehende bleibt unverändert).
#
# Ausgeblendete Inhalte in src/index.html stehen zwischen Markern:
#   <!-- MENUE-START --> … <!-- MENUE-END -->        Speisekarte (auf der Gästeseite nur mit MENUE=1)
#   <!-- VORSCHAU-START --> … <!-- VORSCHAU-END -->  weitere Inhalte, die nur in der Vorschau erscheinen
#   <!-- OHNEMENUE-START --> … <!-- OHNEMENUE-END -->  nur solange das Menü verborgen ist (z. B. „Menü folgt“)
#   (in CSS/JS genauso mit /* … */ statt <!-- … -->)
# Wichtig: .staticrypt.json (Salt) immer mitnehmen, sonst gehen gemerkte Logins verloren.
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${PASSWORT:-}" ] && [ -z "${VORSCHAU_PASSWORT:-}" ]; then
  echo "Bitte PASSWORT (Gästeseite) und/oder VORSCHAU_PASSWORT setzen, z. B. PASSWORT='…' VORSCHAU_PASSWORT='…' ./build.sh" >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Quelle aufbereiten: Fotos als data-URI einbetten (damit sie mitverschlüsselt werden), ausgeblendete Blöcke je nach Seite entfernen
# $1 = Zieldatei, $2 = gaeste | vorschau
quelle() {
python3 - "$1" "$2" <<'PY'
import base64, os, re, sys
ziel, art = sys.argv[1], sys.argv[2]
s = open('src/index.html', encoding='utf-8').read()
def weg(marke):
    global s
    s = re.sub(r'(?:/\*|<!--) ' + marke + r'-START.*?' + marke + r'-END (?:\*/|-->)\n?', '', s, flags=re.S)
if art == 'gaeste':
    if os.environ.get('MENUE') != '1':
        weg('MENUE')
    else:
        weg('OHNEMENUE')
    weg('VORSCHAU')
else:
    # Vorschau: alles sichtbar, Rückmeldungen werden nicht gesendet, Hinweisleiste oben
    weg('OHNEMENUE')
    s = s.replace('PREVIEW: false', 'PREVIEW: true', 1)
    s = s.replace('bar.textContent = "Vorschau · Rückmeldungen werden nicht gespeichert"',
                  'bar.innerHTML = "<b>PREVIEW</b> Alle Inhalte · Zusage nur zum Test"', 1)
    s = s.replace('.preview-bar + nav {',
                  '.preview-bar b { color: #c62828; font-weight: 700; letter-spacing: .14em; margin-right: 6px; }\n  .preview-bar + nav {', 1)
    s = s.replace('<meta name="robots" content="noindex, nofollow">',
                  '<meta name="robots" content="noindex, nofollow, noarchive, nosnippet, noimageindex">', 1)
def inline(m):
    data = base64.b64encode(open('src/' + m.group(1), 'rb').read()).decode()
    return '"data:image/jpeg;base64,' + data + '"'
s = re.sub(r'"(fotos/[^"]+\.jpg)"', inline, s)
open(ziel, 'w', encoding='utf-8').write(s)
PY
}

STATICRYPT="${STATICRYPT:-npx --yes staticrypt@3}"
mkdir -p site
# Eigene Domain (bei IONOS registriert, DNS zeigt auf GitHub Pages)
DOMAIN="${DOMAIN:-diewunderlichsheiraten.de}"
SITE_URL="${SITE_URL:-https://${DOMAIN}}"
FARBEN=(--template-color-primary "#7d8f78" --template-color-secondary "#fbf8f2")

if [ -n "${PASSWORT:-}" ]; then
  quelle "$tmp/index.html" gaeste
  sed "s#__SITE_URL__#${SITE_URL}#g" login-template.html > "$tmp/login-template.html"
  $STATICRYPT "$tmp/index.html" -p "$PASSWORT" -d site --short --remember 90 --template "$tmp/login-template.html" \
    --template-title "Steffi & Moritz: 28.08.2027" \
    --template-instructions "Willkommen! Bitte gebt das Passwort aus eurer Einladung ein." \
    --template-placeholder "Passwort" --template-button "Einladung öffnen" \
    --template-error "Das Passwort stimmt leider nicht." --template-remember "Auf diesem Gerät merken" \
    --template-toggle-show "Passwort anzeigen" --template-toggle-hide "Passwort verbergen" \
    "${FARBEN[@]}"
  echo "Fertig: site/index.html (Gästeseite)"
else
  echo "PASSWORT nicht gesetzt: Gästeseite site/index.html bleibt unverändert."
fi

if [ -n "${VORSCHAU_PASSWORT:-}" ]; then
  mkdir -p "$tmp/vorschau" site/vorschau
  quelle "$tmp/vorschau/index.html" vorschau
  # Login-Vorlage für die Vorschau: keine Link-Vorschau-Tags, eigener Speicherplatz für „merken“,
  # damit sich Gäste- und Vorschau-Login nicht gegenseitig löschen
  sed -e '/property="og:/d' -e '/name="twitter:/d' \
      -e 's#"staticrypt_expiration"#"staticrypt_vorschau_expiration"#' \
      -e 's#"staticrypt_passphrase"#"staticrypt_vorschau_passphrase"#' \
      -e "s#__SITE_URL__#${SITE_URL}#g" login-template.html > "$tmp/vorschau-template.html"
  grep -q staticrypt_vorschau_passphrase "$tmp/vorschau-template.html" || { echo "Vorlage: Speicherschlüssel nicht gefunden" >&2; exit 1; }
  $STATICRYPT "$tmp/vorschau/index.html" -p "$VORSCHAU_PASSWORT" -d site/vorschau --short --remember 90 --template "$tmp/vorschau-template.html" \
    --template-title "Vorschau · Steffi & Moritz" \
    --template-instructions "Interne Vorschau mit noch ausgeblendeten Inhalten." \
    --template-placeholder "Vorschau-Passwort" --template-button "Vorschau öffnen" \
    --template-error "Das Passwort stimmt leider nicht." --template-remember "Auf diesem Gerät merken" \
    --template-toggle-show "Passwort anzeigen" --template-toggle-hide "Passwort verbergen" \
    "${FARBEN[@]}"
  echo "Fertig: site/vorschau/index.html (Vorschau)"
fi

echo "$DOMAIN" > site/CNAME
rm -f site/og-vorschau*.jpg
cp og-vorschau-v5.jpg site/og-vorschau-v5.jpg
cp robots.txt site/robots.txt
