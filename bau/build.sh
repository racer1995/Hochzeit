#!/usr/bin/env bash
# Baut die verschlüsselte Website in ./site
#   Gästeseite:   site/index.html          (ohne ausgeblendete Inhalte)
#   Vorschau:     site/vorschau/index.html (mit allen ausgeblendeten Inhalten, nur per Direktlink, eigenes Passwort)
#   Fotos:        site/f/<id>.bin          (jedes Foto einzeln verschlüsselt, Original-Qualität)
# Nutzung: PASSWORT='...' VORSCHAU_PASSWORT='...' ./build.sh   (beide nötig, der Foto-Schlüssel hängt an beiden)
#
# Fotos stecken nicht mehr als Text in der Seite (das blähte sie auf 5 MB auf), sondern liegen einzeln
# verschlüsselt unter /f/. Die Seite enthält den Schlüssel (selbst verschlüsselt) und lädt die Fotos
# nach dem Login nach Bedarf (siehe fotoUrl() in src/index.html). Erzeugt von bau/fotos.js.
#
# Ausgeblendete Inhalte in src/index.html stehen zwischen Markern:
#   <!-- MENUE-START --> … <!-- MENUE-END -->        Speisekarte (auf der Gästeseite nur mit MENUE=1)
#   <!-- VORSCHAU-START --> … <!-- VORSCHAU-END -->  weitere Inhalte, die nur in der Vorschau erscheinen
#   <!-- OHNEMENUE-START --> … <!-- OHNEMENUE-END -->  nur solange das Menü verborgen ist (z. B. „Menü folgt“)
#   (in CSS/JS genauso mit /* … */ statt <!-- … -->)
# Wichtig: .staticrypt.json (Salt) immer mitnehmen, sonst gehen gemerkte Logins verloren.
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${PASSWORT:-}" ] || [ -z "${VORSCHAU_PASSWORT:-}" ]; then
  echo "Bitte PASSWORT (Gästeseite) und VORSCHAU_PASSWORT setzen, z. B. PASSWORT='…' VORSCHAU_PASSWORT='…' ./build.sh" >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Fotos einzeln verschlüsseln → site/f/*.bin, Zuordnung + Schlüssel nach $tmp/fotos.json
mkdir -p site
rm -rf site/f
SALT=$(python3 -c 'import json; print(json.load(open(".staticrypt.json"))["salt"])')
FOTO_GEHEIMNIS="$PASSWORT"$'\n'"$VORSCHAU_PASSWORT" node fotos.js src site "$SALT" > "$tmp/fotos.json"
export FOTOS_JSON="$tmp/fotos.json"

# Quelle aufbereiten: Fotos als data-URI einbetten (damit sie mitverschlüsselt werden), ausgeblendete Blöcke je nach Seite entfernen
# $1 = Zieldatei, $2 = gaeste | vorschau
quelle() {
python3 - "$1" "$2" <<'PY'
import os, re, sys
ziel, art = sys.argv[1], sys.argv[2]
s = open('src/index.html', encoding='utf-8').read()
# Abschnittsnamen stehen in der Adresse (#ablauf) an derselben Stelle wie persönliche Codes (#CODE). Alle Namen, die
# die Passwortseite für einen ganzen oder abgeschnittenen Code halten könnte (z. B. #geschichte), bekommt sie als Ausnahme
# (SEITEN_ANKER in login-template.html). So kann auch ein neuer Abschnitt nicht als ungültiger Link gemeldet werden.
namen = set(re.findall(r'\bid=["\']?([\w-]+)', s)) | set(re.findall(r'href=["\']#([\w-]+)', s))
wie_code = sorted(n for n in namen if re.fullmatch(r'[A-Za-z0-9]{10}|(?=.*[A-Z0-9])[A-Za-z0-9]{5,16}', n))
open(ziel + '.anker', 'w', encoding='utf-8').write(','.join('"' + n + '"' for n in wie_code))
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
# Fotos: auf die verschlüsselten Einzeldateien verweisen (img-Tags laden per data-foto nach)
import json
karte = json.load(open(os.environ['FOTOS_JSON']))
leer = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7'
def bild(m):
    return 'src="' + leer + '" data-foto="' + karte[m.group(1)] + '"'
s = re.sub(r'src="(fotos/[^"]+\.jpe?g)"', bild, s)
s = re.sub(r'"(fotos/[^"]+\.jpe?g)"', lambda m: '"' + karte[m.group(1)] + '"', s)
if 'fotos/' in re.sub(r'//[^\n]*', '', s):
    sys.exit('Unbekannter Foto-Verweis in src/index.html')
assert s.count('__FOTO_KEY__') == 1, '__FOTO_KEY__ fehlt in src/index.html'
s = s.replace('__FOTO_KEY__', karte['__key__'])
open(ziel, 'w', encoding='utf-8').write(s)
PY
}

STATICRYPT="${STATICRYPT:-npx --yes staticrypt@3}"
mkdir -p site
# Eigene Domain (bei IONOS registriert, DNS zeigt auf GitHub Pages)
DOMAIN="${DOMAIN:-diewunderlichsheiraten.de}"
SITE_URL="${SITE_URL:-https://${DOMAIN}}"
# Adresse des Google-Skripts (für persönliche Gäste-Links auf der Passwortseite), aus src/index.html
GAST_API=$(grep -o 'RSVP_URL: "https://script.google.com/[^"]*"' src/index.html | head -1 | sed 's/^RSVP_URL: "//; s/"$//')
FARBEN=(--template-color-primary "#7d8f78" --template-color-secondary "#fbf8f2")

if [ -n "${PASSWORT:-}" ]; then
  quelle "$tmp/index.html" gaeste
  # Persönliche Gäste-Links auch auf der Gästeseite eingeschaltet (Mo, 23.12.2026, Beta-Test).
  # Welche Links funktionieren, entscheidet das Google-Skript: solange LINKS_FUER_ALLE = false nur Testzeilen.
  sed -e "s#__SITE_URL__#${SITE_URL}#g" \
      -e "s#window.SEITEN_ANKER = \[\];#window.SEITEN_ANKER = [$(cat "$tmp/index.html.anker")];#" \
      -e 's#window.GAESTELINKS = false;#window.GAESTELINKS = true;#' \
      -e "s#__GAST_API__#${GAST_API}#" login-template.html > "$tmp/login-template.html"
  grep -q 'window.SEITEN_ANKER = \[' "$tmp/login-template.html" || { echo "Vorlage: Abschnittsnamen nicht eingesetzt" >&2; exit 1; }
  grep -q 'window.GAESTELINKS = true;' "$tmp/login-template.html" || { echo "Vorlage: Gäste-Links-Schalter nicht gefunden" >&2; exit 1; }
  $STATICRYPT "$tmp/index.html" -p "$PASSWORT" -d site --short --remember 90 --template "$tmp/login-template.html" \
    --template-title "Steffi & Moritz: 28.08.2027" \
    --template-instructions "Willkommen! Bitte öffnet die Seite über euren persönlichen Link oder gebt das Passwort ein." \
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
      -e "s#__SITE_URL__#${SITE_URL}#g" \
      -e "s#window.SEITEN_ANKER = \[\];#window.SEITEN_ANKER = [$(cat "$tmp/vorschau/index.html.anker")];#" \
      -e 's#window.GAESTELINKS = false;#window.GAESTELINKS = true;#' \
      -e 's#window.GAST_SEITE = "gaeste";#window.GAST_SEITE = "vorschau";#' \
      -e "s#__GAST_API__#${GAST_API}#" login-template.html > "$tmp/vorschau-template.html"
  grep -q 'window.SEITEN_ANKER = \[' "$tmp/vorschau-template.html" || { echo "Vorlage: Abschnittsnamen nicht eingesetzt" >&2; exit 1; }
  grep -q 'window.GAESTELINKS = true;' "$tmp/vorschau-template.html" || { echo "Vorlage: Gäste-Links-Schalter nicht gefunden" >&2; exit 1; }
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
