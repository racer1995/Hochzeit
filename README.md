# Hochzeit

Verschlüsselte Einladungswebsite (StatiCrypt). Inhalte sind nur mit Passwort lesbar.

## Wie die Seite gebaut wird
- `bau/quelle.tar.gz.age`: die Quelle (Texte + Fotos), mit [age](https://age-encryption.org) verschlüsselt. Lesbar nur mit dem privaten Schlüssel im Repo-Secret `QUELL_SCHLUESSEL`.
- Bei jeder Änderung in `bau/` baut die GitHub Action `.github/workflows/bauen.yml` die Seite, verschlüsselt sie mit den Passwörtern aus den Secrets `PASSWORT` und `VORSCHAU_PASSWORT` und legt `index.html` und `vorschau/index.html` hier ab.
- `bau/.staticrypt.json` enthält das Salt. Nicht ändern, sonst müssen alle Gäste das Passwort neu eingeben.
- Quelle aktualisieren: `bau/quelle-verschluesseln.sh <Ordner mit src/>`, dann committen und pushen.
- Speisekarte freischalten: Repo-Variable `MENUE` = `1` setzen (Settings → Secrets and variables → Actions → Variables) und die Action neu starten.
