#!/usr/bin/env node
// Verschlüsselt alle Fotos aus <quelle>/fotos einzeln (AES-256-GCM) nach <ziel>/f/<id>.bin.
// Die Fotos bleiben dabei Byte für Byte gleich (kein Qualitätsverlust), sie stecken nur nicht mehr
// als Text in der Seite, sondern werden nach dem Login einzeln geladen und im Browser entschlüsselt.
//
// Nutzung: FOTO_GEHEIMNIS='…' node fotos.js <quelle> <ziel> <salt-hex>
// Ausgabe (stdout): JSON {"fotos/01.jpg": "/f/<id>.bin", …, "__key__": "<hex>"}
//
// Schlüssel: PBKDF2-SHA256 (600 000 Runden) aus FOTO_GEHEIMNIS und dem StatiCrypt-Salt, damit er bei
// jedem Bau gleich bleibt. IV und Dateiname werden aus dem Foto abgeleitet (HMAC): gleiche Fotos ergeben
// gleiche Dateien, das Repo wächst also nicht bei jedem Bau.
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");

const [quelle, ziel, salt] = process.argv.slice(2);
const geheimnis = process.env.FOTO_GEHEIMNIS;
if (!quelle || !ziel || !salt || !geheimnis) {
  console.error("Nutzung: FOTO_GEHEIMNIS='…' node fotos.js <quelle> <ziel> <salt-hex>");
  process.exit(1);
}
const key = crypto.pbkdf2Sync(geheimnis, Buffer.from("fotos:" + salt), 600000, 32, "sha256");
const hmac = (label, data) => crypto.createHmac("sha256", key).update(label).update(data).digest();

const ordner = path.join(quelle, "fotos");
fs.mkdirSync(path.join(ziel, "f"), { recursive: true });
const karte = {};
for (const name of fs.readdirSync(ordner).sort()) {
  if (!/\.jpe?g$/i.test(name)) continue;
  const daten = fs.readFileSync(path.join(ordner, name));
  const iv = hmac("iv", daten).subarray(0, 12);
  const id = hmac("id", daten).subarray(0, 12).toString("hex");
  const c = crypto.createCipheriv("aes-256-gcm", key, iv);
  const inhalt = Buffer.concat([iv, c.update(daten), c.final(), c.getAuthTag()]);
  fs.writeFileSync(path.join(ziel, "f", id + ".bin"), inhalt);
  karte["fotos/" + name] = "/f/" + id + ".bin";
}
karte.__key__ = key.toString("hex");
process.stdout.write(JSON.stringify(karte));
