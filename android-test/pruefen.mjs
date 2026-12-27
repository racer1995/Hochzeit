// Prüft die Platzhalterseite in Chrome auf dem Android-Emulator: echte Tipps, Wischer und Tastatur über adb,
// Messwerte über die Chrome-Entwicklerschnittstelle. Probelauf am PC ohne Android: ART=lokal.
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import {execFileSync, execSync} from 'node:child_process';
const LOKAL = process.env.ART === 'lokal', AUS = process.env.AUS || 'aus', HIER = import.meta.dirname, BASIS = 'http://localhost:8123';
fs.mkdirSync(AUS + '/bilder', {recursive: true});
const warte = ms => new Promise(r => setTimeout(r, ms));
const log = (...a) => { const z = new Date().toISOString().slice(11, 19) + ' ' + a.join(' '); console.log(z); fs.appendFileSync(AUS + '/verlauf.txt', z + '\n'); };

// ---------- Schein-Server ----------
const gast = {
  TESTPAAR01: {anrede: 'Lnaeb Tina, lnaeber Otto', anrede_kinder: 'und Rita', solo: false, erwachsene: [{name: 'Tina', begleitung: false}, {name: 'Otto', begleitung: false}], kinder: [{name: 'Rita', alter: null, gruppe: ''}], willkommen: 'Ein erfundener Testtext nur für diese Prüfung. Er ist ein paar Zeilen lang.\nUnd hat einen Umbruch.'},
  TESTSOLO02: {anrede: 'Lnaeber Emil', anrede_kinder: '', solo: true, erwachsene: [{name: 'Emil', begleitung: false}, {name: 'Begleitung', begleitung: true}], kinder: [], willkommen: ''}
};
let gesendet = [], fehlerNoch = 0;
const typ = {'.html': 'text/html; charset=utf-8', '.woff2': 'font/woff2', '.svg': 'image/svg+xml', '.png': 'image/png', '.ico': 'image/x-icon'};
http.createServer((q, a) => {
  const u = new URL(q.url, BASIS);
  if (u.pathname === '/api') {
    let t = ''; q.on('data', d => t += d); q.on('end', () => {
      const p = Object.fromEntries(new URLSearchParams(t)); const aus = o => setTimeout(() => { a.writeHead(200, {'content-type': 'application/json'}); a.end(JSON.stringify(o)); }, 300);
      if (p.aktion === 'gast') { const g = gast[p.code]; return aus(g ? {ok: true, ...g, antwort: g.antwort || null, frist: '1. Januar 2030', frist_iso: '2030-01-01T22:59:59Z', frist_vorbei: false, aendern_gesperrt: false, stand: '', ...(p.pw === '1' ? {pw: 'test1234'} : {})} : {ok: false}); }
      gesendet.push(p); if (fehlerNoch > 0) { fehlerNoch--; return aus({ok: false, error: 'Test'}); }
      if (gast[p.code]) gast[p.code].antwort = {teilnahme: p.teilnahme, kommen: p.kommen, kinder_alter: p.kinder_alter, essen: p.essen, nachricht: p.nachricht, datum: '27.12.2026'};
      aus({ok: true});
    }); return;
  }
  const f = path.join(HIER, 'seite', u.pathname === '/' ? 'index.html' : path.normalize(u.pathname));
  fs.readFile(f, (e, d) => { a.writeHead(e ? 404 : 200, {'content-type': typ[path.extname(f)] || 'application/octet-stream', 'cache-control': 'no-store'}); a.end(e ? '' : d); });
}).listen(8123);

// ---------- Gerät ----------
const adb = (...a) => { try { return execFileSync('adb', a, {encoding: 'utf8', timeout: 60000, stdio: ['ignore', 'pipe', 'pipe']}); } catch (e) { log('adb-Fehler', a.join(' ').slice(0, 90), String(e.stderr || e.message).slice(0, 120)); return ''; } };
const sh = c => LOKAL ? '' : adb('shell', c);
let ws, nr = 0, offen = {}, PORT = LOKAL ? 9333 : 9222, B = 1080, H = 2400;
async function verbinden() {
  for (let i = 0; i < 25; i++) { try {
    if (!LOKAL) adb('forward', 'tcp:9222', 'localabstract:chrome_devtools_remote');
    const l = (await (await fetch(`http://127.0.0.1:${PORT}/json`, {signal: AbortSignal.timeout(5000)})).json()).filter(t => t.type === 'page' && t.webSocketDebuggerUrl);
    // nur der sichtbare Tab zählt: Ein zweiter Startversuch lässt sonst einen verdeckten Tab zurück
    for (const t of [...l.filter(t => t.url.startsWith(BASIS)), ...l.filter(t => !t.url.startsWith(BASIS))]) {
      ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise((r, x) => { ws.onopen = r; ws.onerror = x; });
      ws.onmessage = m => { const d = JSON.parse(m.data); if (offen[d.id]) { offen[d.id](d); delete offen[d.id]; } };
      const v = LOKAL || await Promise.race([cdp('Runtime.evaluate', {expression: 'document.visibilityState', returnByValue: true}).then(r => r.result.value === 'visible').catch(() => false), warte(4000).then(() => false)]);
      if (v) { await cdp('Page.enable'); return; } ws.close();
    } throw 0; } catch (e) { await warte(1500); } }
  throw new Error('keine Verbindung zu Chrome');
}
const cdp = (method, params = {}) => new Promise((r, x) => { const id = ++nr; const u = setTimeout(() => { delete offen[id]; x(new Error('Zeitüberschreitung ' + method)); }, 20000); offen[id] = d => { clearTimeout(u); d.error ? x(new Error(d.error.message)) : r(d.result); }; ws.send(JSON.stringify({id, method, params})); });
async function js(c) { const f = `(async()=>{${/\breturn\b/.test(c) ? c : 'return ' + c}})()`; const r = await cdp('Runtime.evaluate', {expression: f, awaitPromise: true, returnByValue: true, userGesture: false}); if (r.exceptionDetails) throw new Error('JS: ' + (r.exceptionDetails.exception?.description || '').slice(0, 200)); return r.result.value; }
let oben = 0, unten = 0, links = 0, quer = false, modus = 'hell';
async function bild(n) { try { await js('return new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(()=>setTimeout(()=>r(1),700))))'); } catch (e) {}
  const f = `${AUS}/bilder/${modus}-${n}`; let d;
  if (LOKAL) d = Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'); else if (!scWeg) for (let i = 0; i < 2; i++) { // vor dem Bild kann eine Warnung stehen
    try { d = execFileSync('adb', ['exec-out', 'screencap', '-p'], {maxBuffer: 5e7, timeout: 60000}); const k = d.indexOf(Buffer.from([0x89, 0x50, 0x4e, 0x47])); if (k > 0) d = d.subarray(k); if (k >= 0 && d.length > 5000) break; log('Bildschirmfoto unbrauchbar:', d.length, d.subarray(0, 150).toString().replace(/[^ -~]/g, '.')); } catch (e) { log('Bildschirmfoto:', String(e.message).slice(0, 100)); } d = null; await warte(2000);
  }
  if (!d) { // Ersatz 1: Bild direkt vom Emulator, Ersatz 2: nur die Seite über Chrome
    const o = '/tmp/emubild'; fs.rmSync(o, {recursive: true, force: true}); fs.mkdirSync(o); adb('emu', 'screenrecord', 'screenshot', o); await warte(1200); const l = fs.readdirSync(o);
    if (l.length) { d = fs.readFileSync(o + '/' + l[0]); scWeg = 1; } else { d = Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'); scWeg = 2; }
  }
  fs.writeFileSync(f + '.png', d); execFileSync('convert', [f + '.png', '-quality', '80', f + '.jpg']); const p = f + '.png'; letztes = p; if (vorletztes && vorletztes !== p) fs.rmSync(vorletztes, {force: true}); vorletztes = p; return `${modus}-${n}.jpg`;
}
let letztes, vorletztes, scWeg = 0; // 0 = screencap, 1 = Emulator, 2 = Chrome
const punktfarbe = (x, y) => execSync(`convert '${letztes}' -format '%[pixel:p{${Math.round(x)},${Math.round(y)}}]' info:`, {encoding: 'utf8'}).match(/[\d.]+/g).slice(0, 3).map(Number);
const HORCH = `if(!window.__h){window.__h=1;addEventListener('pointerdown',e=>{window.__t={x:e.clientX,y:e.clientY,el:e.target}},true)}`;
async function tippPx(x, y) { if (LOKAL) { const d = await js('devicePixelRatio'); const p = [{x: x / d, y: y / d}]; await cdp('Input.dispatchTouchEvent', {type: 'touchStart', touchPoints: p}); await cdp('Input.dispatchTouchEvent', {type: 'touchEnd', touchPoints: []}); } else sh(`input tap ${Math.round(x)} ${Math.round(y)}`); }
async function wisch(x1, y1, x2, y2, ms = 300) { // Anteile der Bildschirmgröße
  const [b, h] = quer ? [H, B] : [B, H];
  if (LOKAL) { const d = await js('devicePixelRatio'); const pt = (x, y) => [{x: x * b / d, y: y * h / d}]; await cdp('Input.dispatchTouchEvent', {type: 'touchStart', touchPoints: pt(x1, y1)}); for (let i = 1; i <= 12; i++) { await cdp('Input.dispatchTouchEvent', {type: 'touchMove', touchPoints: pt(x1 + (x2 - x1) * i / 12, y1 + (y2 - y1) * i / 12)}); await warte(ms / 12); } await cdp('Input.dispatchTouchEvent', {type: 'touchEnd', touchPoints: []}); }
  else sh(`input swipe ${Math.round(x1 * b)} ${Math.round(y1 * h)} ${Math.round(x2 * b)} ${Math.round(y2 * h)} ${ms}`);
}
const taste = async k => { if (!LOKAL) return void sh(`input keyevent ${k}`); if (k === 'BACK') { const h = await cdp('Page.getNavigationHistory'); if (h.currentIndex > 0) await cdp('Page.navigateToHistoryEntry', {entryId: h.entries[h.currentIndex - 1].id}); } else if (k === 'ENTER') { await cdp('Input.dispatchKeyEvent', {type: 'keyDown', key: 'Enter', windowsVirtualKeyCode: 13, text: '\r'}); await cdp('Input.dispatchKeyEvent', {type: 'keyUp', key: 'Enter', windowsVirtualKeyCode: 13}); } };
const text = async t => { if (LOKAL) await cdp('Input.insertText', {text: t}); else sh(`input text '${t.replace(/ /g, '%s')}'`); await warte(700); };
const tastaturDa = () => LOKAL ? false : /mInputShown=true/.test(sh('dumpsys input_method | grep mInputShown'));
const tastaturWeg = async () => { if (tastaturDa()) { await taste('BACK'); await warte(1200); } };
// Fenster von Chrome/Android wegtippen, die sich über die Seite legen
function dialogWeg() {
  if (LOKAL) return ''; sh('uiautomator dump /data/local/tmp/u.xml >/dev/null 2>&1'); const x = sh('cat /data/local/tmp/u.xml'); if (!x) return '';
  for (const w of ['No thanks', 'Never', 'Not now', 'Got it', 'No, thanks', 'Skip', 'Use without an account', 'Close app', 'Wait', "Don't allow", 'Don’t allow', 'Dismiss', 'OK', 'Nein danke', 'Nein, danke', 'Nie', 'Nicht jetzt', 'Überspringen', 'Ohne Konto verwenden', 'Nicht zulassen', 'Schließen']) {
    const m = x.match(new RegExp(`text="${w}"[^>]*bounds="\\[(\\d+),(\\d+)\\]\\[(\\d+),(\\d+)\\]"`, 'i')); if (m) { sh(`input tap ${(+m[1] + +m[3]) / 2 | 0} ${(+m[2] + +m[4]) / 2 | 0}`); log('Fenster weggetippt:', w); return w; } }
  return '';
}
const lage = s => js(`const e=${s.startsWith('(') ? s : `document.querySelector(${JSON.stringify(s)})`};if(!e)return null;const r=e.getBoundingClientRect(),v=visualViewport;return{l:r.left,o:r.top,r:r.right,u:r.bottom,ih:innerHeight,iw:innerWidth,vo:v.offsetTop,vl:v.offsetLeft,vh:v.height,z:v.scale,d:devicePixelRatio}`);
async function tipp(s, {mitte = true, anteilY = .5} = {}) {
  if (mitte) { await js(`const e=${s.startsWith('(') ? s : `document.querySelector(${JSON.stringify(s)})`};const r=e.getBoundingClientRect(),v=visualViewport;if(r.top<v.offsetTop+100||r.bottom>v.offsetTop+v.height-30)e.scrollIntoView({block:'center',behavior:'instant'});return 1`); await warte(500); }
  for (let i = 0; i < 3; i++) {
    await js(HORCH + ';window.__t=null;return 1'); const r = await lage(s); if (!r) throw new Error('nicht gefunden: ' + s);
    if (!LOKAL && !tastaturDa()) oben = unten - r.ih * r.d;
    const cx = (r.l + r.r) / 2, cy = r.o + (r.u - r.o) * anteilY;
    await tippPx(links + (cx - r.vl) * r.d * r.z, oben + (cy - r.vo) * r.d * r.z); await warte(450);
    let t; try { t = await js(`if(!window.__t)return null;const e=${s.startsWith('(') ? s : `document.querySelector(${JSON.stringify(s)})`};return{x:__t.x,y:__t.y,ok:!e||!__t.el.isConnected||(e.contains(__t.el)||__t.el.contains(e))}`); } catch (e) { return true; }
    if (t && t.ok) return true;
    if (t) { const v = (cy - t.y) * r.d; if (Math.abs(v) > 6) { oben += v; log(`Tipp ${s.slice(0, 40)}: Lage um ${v | 0}px berichtigt`); } else { log(`Tipp ${s.slice(0, 40)}: etwas liegt darüber`); if (i) return false; } }
    else { if (!(await js('window.__h===1').catch(() => 0))) return true; dialogWeg(); await warte(800); if (i === 2) throw new Error('Tippen kommt nicht an'); }
  }
  return false;
}
async function auf(u, {frisch = false} = {}) {
  if (frisch) { await cdp('Page.navigate', {url: BASIS + '/kontrolle.html?' + Date.now()}); await warte(900); await js('localStorage.clear();sessionStorage.clear();return 1'); }
  await cdp('Page.navigate', {url: BASIS + u}); await warte(2500);
}
async function bisWahr(c, ms = 9000) { const e = Date.now() + ms; while (Date.now() < e) { try { if (await js(c)) return true; } catch (x) {} await warte(300); } return false; }
// Bilder pro Sekunde, die Chrome gerade zeichnet: Unter Last stockt der Simulator, weiches Rollen bewegt sich dann nicht
const bilder = async () => { await js(`window.__b=0;window.__bn=(window.__bn||0)+1;const n=__bn;(function f(){if(n===__bn){__b++;requestAnimationFrame(f)}})();return 1`); await warte(1000); return js('__b'); };
async function warmlaufen() { if (LOKAL) return;
  for (let v = 1; v <= 4; v++) { let gut = 0; const ende = Date.now() + 60000;
    while (gut < 8 && Date.now() < ende) { const b = await bilder().catch(() => -1); gut = b >= 20 ? gut + 1 : 0; if (b < 0) break; }
    if (gut >= 8) { log('Simulator läuft flüssig'); ablegen(); return; }
    log(`Simulator läuft nicht flüssig, Chrome neu starten (${v})`); ablegen(); try { await chromeStart(); } catch (e) { log(e.message); } }
}
async function login() { await auf('/', {frisch: true}); await js(`document.getElementById('staticrypt-password').value='test1234';document.querySelector('#staticrypt-form input[type=submit]').click();return 1`); if (!await bisWahr(`!!document.getElementById('rsvp-form')`, 15000)) throw new Error('Seite öffnet sich nicht'); await warte(1200); }
const breite = () => js(`const b=document.documentElement.clientWidth,l=[];const inScroll=e=>{for(let p=e.parentElement;p&&p!==document.body;p=p.parentElement){const o=getComputedStyle(p).overflowX;if(o!=='visible')return true}return false};document.querySelectorAll('body *').forEach(e=>{const r=e.getBoundingClientRect();if(r.width&&(r.right>b+1||r.left<-1)&&getComputedStyle(e).position!=='fixed'&&!inScroll(e)&&!(e.name==='website'))l.push(e.tagName+'.'+(e.className.baseVal??e.className)+'#'+e.id+' '+Math.round(r.left)+'…'+Math.round(r.right))});const abg=[...document.querySelectorAll('h1,h2,h3,p,a,button,label,span,b')].filter(e=>{if(!e.offsetWidth||!e.childNodes.length)return false;const o=getComputedStyle(e);return o.overflowX==='hidden'&&e.scrollWidth>e.clientWidth+2}).map(e=>e.tagName+'.'+e.className);return{b,iw:innerWidth,sw:document.documentElement.scrollWidth,l:l.slice(0,8),abg:abg.slice(0,5)}`);
const sichtbar = async s => { const r = await lage(s); const nav = await js(`const n=document.querySelector('nav');return n?n.getBoundingClientRect().bottom:0`); return {...r, nav, ok: r.o >= Math.max(r.vo, nav) - 1 && r.u <= r.vo + r.vh + 1}; };

// ---------- Prüfpunkte ----------
const erg = []; let gruppe = '';
const speichern = () => fs.writeFileSync(AUS + '/ergebnis.json', JSON.stringify(erg, null, 1));
// Störungen des simulierten Geräts (Status „Testproblem“) werden einmal wiederholt, Fehler der Seite nicht
async function punkt(name, f) {
  if (process.env.PUNKT && !new RegExp(process.env.PUNKT).test(name)) return;
  await einPunkt(name, f); if (erg.at(-1).status !== 'Testproblem') return;
  const alt = erg.pop(); log(`wiederhole: ${name}`); if (gruppe !== 'Passwortseite') await login().catch(e => log('Anmelden vor Wiederholung: ' + e.message)); await einPunkt(name, f); erg.at(-1).text += ` | zweiter Anlauf, erster: ${alt.text.slice(0, 160)}`; speichern();
}
async function einPunkt(name, f) {
  const e = {modus, gruppe, name, status: 'bestanden', text: '', bilder: []}; const t0 = Date.now(); const h = {bild: async n => { const b = await bild(n); e.bilder.push(b); return b; }, fehler: t => { e.status = 'Fehler'; e.text += (e.text ? ' | ' : '') + t; }, info: t => { e.text += (e.text ? ' | ' : '') + t; }, nicht: t => { e.status = 'nicht geprüft'; e.text += t; }};
  try { await Promise.race([f(h), warte(150000).then(() => { throw new Error('dauert über 150 s'); })]); } catch (x) { if (/KEIN DREHEN/.test(x.message)) { e.text += (e.text ? ' | ' : '') + 'Querformat hier nicht geprüft (Drehen bringt das simulierte Android zum Absturz)'; if (/^quer/.test(name)) e.status = 'nicht geprüft'; } else { e.status = 'Testproblem'; e.text += ' ' + String(x.message || x).slice(0, 300); try { await h.bild('problem-' + erg.length); } catch (y) {} try { dialogWeg(); await verbinden(); } catch (y) { // andere App vorn oder Seite hängt: Chrome neu starten und Einladung wieder öffnen
      log('nach Problem: Chrome neu starten'); try { LOKAL ? await verbinden() : await chromeStart(); if (gruppe !== 'Passwortseite') await login(); } catch (z) { log('Neustart misslungen: ' + z.message); } } } }
  e.s = Math.round((Date.now() - t0) / 1000); erg.push(e); speichern(); log(`[${modus}] ${e.status}: ${gruppe} / ${name} (${e.s}s) ${e.text}`);
}
const ablegen = () => { if (process.env.ABLEGEN) try { execSync(process.env.ABLEGEN, {stdio: 'ignore', timeout: 90000}); } catch (e) { log('Zwischenstand nicht abgelegt'); } };
const feld = async (h, s, wert, name) => {
  await tipp(s); await warte(1500); const da = tastaturDa(); if (!LOKAL && !da) h.fehler(`${name}: Tastatur öffnet sich nicht`);
  let v = await sichtbar(s); if (!v.ok) { await warte(1200); v = await sichtbar(s); }
  if (!v.ok) h.fehler(`${name}: Feld bei offener Tastatur verdeckt (oben ${v.o | 0}, unten ${v.u | 0}, sichtbar ${v.vo + Math.max(0, v.nav - v.vo) | 0}–${v.vo + v.vh | 0})`);
  if (v.z > 1.01) h.fehler(`${name}: Seite zoomt ungewollt auf ${v.z.toFixed(2)}`);
  await js(`const e=${s.startsWith('(') ? s : `document.querySelector(${JSON.stringify(s)})`};e.select&&e.select();return 1`); await text(wert);
  const ist = await js(`${s.startsWith('(') ? s : `document.querySelector(${JSON.stringify(s)})`}.value`); if (ist.trim() !== wert) h.fehler(`${name}: getippt „${wert}“, im Feld steht „${ist}“`);
};

async function gruppePasswort() {
  gruppe = 'Passwortseite';
  await punkt('hoch: Darstellung, nichts zu breit, bleibt hell', async h => { await auf('/', {frisch: true}); await bisWahr(`!document.getElementById('staticrypt_content').classList.contains('hidden')`); await h.bild('passwort-hoch'); const b = await breite(); if (b.sw > b.b || b.l.length) h.fehler(`${b.sw}px statt ${b.b}px: ${b.l}`); h.info(`Breite ${b.b}`); const f = punktfarbe(B * .03, H * .5); if (f[0] < 230) h.fehler('Hintergrund dunkel ' + f); });
  await punkt('Feld antippen, Tastatur, falsches und richtiges Passwort', async h => {
    await feld(h, '#staticrypt-password', 'falsch', 'Passwort'); await h.bild('passwort-tastatur'); const k = await sichtbar('.staticrypt-decrypt-button'); h.info(`Feld ${(await sichtbar('#staticrypt-password')).ok ? 'ganz' : 'nur teilweise'} sichtbar`); h.info(k.ok ? 'Knopf neben Tastatur sichtbar' : 'Knopf bei offener Tastatur verdeckt (scrollen oder Enter)');
    await taste('ENTER'); if (!await bisWahr(`!document.getElementById('staticrypt-error').classList.contains('hidden')`, 12000)) h.fehler('keine Fehlermeldung'); else { await warte(600); const s = await sichtbar('#staticrypt-error'); if (!s.ok) h.fehler('Fehlermeldung verdeckt'); } await h.bild('passwort-falsch');
    await js(`document.getElementById('staticrypt-password').value='';return 1`); await tipp('#staticrypt-password'); await text('test1234'); await taste('ENTER'); await warte(1200); await h.bild('passwort-funkelspur');
    if (!await bisWahr(`!!document.getElementById('rsvp-form')`, 15000)) h.fehler('Einladung öffnet sich nicht'); await warte(1500); await h.bild('start'); const w = dialogWeg(); if (w) h.info('Chrome zeigte ein eigenes Fenster: ' + w); });
  await punkt('quer: alles ohne Scrollen sichtbar', async h => { await auf('/', {frisch: true}); await drehen(true); await h.bild('passwort-quer'); const r = await js(`const a=['h1','#cd-titel','.cd','.scene','.hint','#staticrypt-password','.staticrypt-decrypt-button'].map(s=>{const r=document.querySelector(s).getBoundingClientRect();return[s,r.top,r.bottom]});return{a,h:innerHeight,y:scrollY,w:innerWidth}`); const x = r.a.filter(a => a[1] < -1 || a[2] > r.h + 1); if (x.length) h.fehler(`nicht im Bild (${r.w}×${r.h}): ` + x.map(a => a[0] + ' ' + (a[1] | 0) + '–' + (a[2] | 0)).join(', ')); else h.info(`${r.w}×${r.h}`); const b = await breite(); if (b.l.length) h.fehler('zu breit ' + b.l); });
  await punkt('quer: mit Tastatur', async h => { if (LOKAL) return h.nicht('lokal'); if (process.env.OHNE_DREHEN) throw new Error('KEIN DREHEN'); await tipp('#staticrypt-password'); await warte(2000); await h.bild('passwort-quer-tastatur'); const s = await sichtbar('#staticrypt-password'); if (!s.ok) h.fehler(`Feld verdeckt (${s.o | 0}–${s.u | 0}, sichtbar ${s.vo | 0}–${s.vo + s.vh | 0})`); await tastaturWeg(); });
  await drehen(false);
}
async function drehen(q) { if (process.env.OHNE_DREHEN) { if (q) throw new Error('KEIN DREHEN'); return; } quer = q; if (LOKAL) await cdp('Emulation.setDeviceMetricsOverride', {width: q ? 915 : 412, height: q ? 412 : 780, deviceScaleFactor: 2.625, mobile: true}); else sh(`settings put system accelerometer_rotation 0; settings put system user_rotation ${q ? 1 : 0}`); await warte(3500); try { await eichen(); } catch (e) { log('nach dem Drehen: ' + e.message); await verbinden(); await warte(1500); await eichen(); } }
async function eichen() { // Lage der Seite auf dem Bildschirm bestimmen
  if (LOKAL) { oben = 0; unten = await js('innerHeight*devicePixelRatio'); return; }
  await js(HORCH + `;window.__t=null;window.__sperr=e=>{e.preventDefault();e.stopImmediatePropagation()};addEventListener('click',__sperr,true);return 1`);
  const [b, h] = quer ? [H, B] : [B, H]; const y = h * (quer ? .6 : .5); const x = b * .3; sh(`input tap ${x | 0} ${y | 0}`); await warte(700);
  const r = await js(`removeEventListener('click',__sperr,true);return{t:window.__t&&{x:__t.x,y:__t.y},ih:innerHeight,d:devicePixelRatio}`);
  if (r.t) { oben = y - r.t.y * r.d; unten = oben + r.ih * r.d; links = x - r.t.x * r.d; if (Math.abs(links) < 4) links = 0; } else log('Eichung ohne Treffer'); log(`Eichung ${quer ? 'quer' : 'hoch'}: links ${links | 0}, oben ${oben | 0}, unten ${unten | 0}, dpr ${r.d}, innen ${r.ih}`);
}
async function gruppeMenue() {
  gruppe = 'Menüleiste'; await login();
  for (const ein of [false, true]) await punkt(`alle Sprungziele, Adressleiste ${ein ? 'eingeklappt' : 'sichtbar'}`, async h => {
    const n = await js(`document.querySelectorAll('nav li a').length`); const messung = [];
    for (let i = 0; i < n; i++) {
      await js(`scrollTo({top:${ein ? 1500 : 0},behavior:'instant'});return 1`); await warte(300); if (ein) { await wisch(.5, .75, .5, .35, 350); await warte(900); }
      const S = `(document.querySelectorAll('nav li a')[${i}])`;
      for (let k = 0; k < 4; k++) { const r = await js(`const u=document.querySelector('nav ul').getBoundingClientRect(),a=document.querySelectorAll('nav li a')[${i}].getBoundingClientRect(),m=(a.left+a.right)/2;return m>u.right-40?1:m<u.left+40?-1:0`); if (!r) break; await tipp(r > 0 ? 'nav .pfeil.r' : 'nav .pfeil.l', {mitte: false}); await warte(900); }
      if (!await tipp(S, {mitte: false})) h.fehler(`Punkt ${i + 1} nicht antippbar`); const spur = []; for (let q = 0, alt = -1; q < 14; q++) { await warte(450); const y = await js('scrollY'); spur.push(y | 0); if (q > 3 && y === alt) break; alt = y; }
      const r = await js(`const a=document.querySelectorAll('nav li a')[${i}],s=document.querySelector(a.getAttribute('href')),t=s.querySelector('h2').getBoundingClientRect(),n=document.querySelector('nav').getBoundingClientRect();return{z:a.getAttribute('href'),sec:s.getBoundingClientRect().top-n.bottom,h2o:t.top-n.bottom,h2u:t.bottom,ih:innerHeight,on:a.classList.contains('on'),n:n.top,ende:innerHeight+scrollY>=document.documentElement.scrollHeight-4}`);
      messung.push(`${r.z} ${Math.round(r.h2o)}`);
      if (r.h2o < -1 || r.h2u > r.ih) { if (!LOKAL && await bilder() < 10) throw new Error('Bildaufbau stockt'); h.fehler(`${r.z}: Überschrift nicht zu sehen (${r.h2o | 0}), Verlauf ${spur}`); } else if (r.h2o > 150 && !r.ende) h.fehler(`${r.z}: Überschrift erst ${r.h2o | 0}px unter der Leiste`); if (!r.on) h.fehler(`${r.z}: nicht markiert`); if (Math.abs(r.n) > 1) h.fehler(`Leiste steht bei ${r.n}px`);
      if (i === 3 || r.h2o < -1 || !r.on) await h.bild(`menue-${ein ? 'ein' : 'aus'}-${i + 1}`);
    } h.info('Abstand Überschrift zu Leiste: ' + messung.join(', ')); });
  await punkt('Sprung zur Anmeldung zehnmal direkt nach dem Wischen', async h => { const aus = []; let haenger = 0, gestoppt = 0;
    for (let i = 0; i < 10; i++) { await js(`scrollTo({top:1500,behavior:'instant'});document.querySelector('nav ul').scrollLeft=0;return 1`); await warte(300); await wisch(.5, .75, .5, .35, 350); await warte(i % 2 ? 1000 : 150); await tipp(`(document.querySelectorAll('nav li a')[3])`, {mitte: false}); await warte(i % 2 ? 2500 : 3500); const d = await js(`document.querySelector('#rsvp h2').getBoundingClientRect().top-document.querySelector('nav').getBoundingClientRect().bottom`); const an = await js(`document.querySelectorAll('nav li a')[3].classList.contains('on')`); aus.push(Math.round(d)); if (d < -1 || d > 150) { an ? haenger++ : gestoppt++; await h.bild('sprung-haenger-' + i); } }
    h.info('Abstand: ' + aus.join(', ')); if (gestoppt) h.info(`${gestoppt}-mal hat das Tippen nur das Ausrollen gestoppt (normal bei Android)`); if (haenger) h.fehler(`${haenger} von 10 Sprüngen: Punkt markiert, Seite bleibt aber stehen`); });
  await punkt('jeder Sprung, wenn die Leiste nachrücken muss, auch nach „Zurück“', async h => { const n = await js(`document.querySelectorAll('nav li a').length`); const erst = [], dann = [], weg = [];
    const abstand = i => js(`const a=document.querySelectorAll('nav li a')[${i}],s=document.querySelector(a.getAttribute('href'));return Math.round(s.querySelector('h2').getBoundingClientRect().top-document.querySelector('nav').getBoundingClientRect().bottom)`);
    for (let i = 0; i < n; i++) for (const liste of [erst, dann]) { await js(`const u=document.querySelector('nav ul'),li=document.querySelectorAll('nav li a')[${i}].parentElement;scrollTo({top:0,behavior:'instant'});u.scrollTo({left:Math.max(0,li.offsetLeft+li.offsetWidth-u.clientWidth+20),behavior:'instant'});return 1`); await warte(1000); await js(`document.querySelectorAll('nav li a')[${i}].click();return 1`); await warte(3600); liste.push(await abstand(i));
      const l = await js(`const a=document.querySelectorAll('nav li a')[${i}].getBoundingClientRect(),u=document.querySelector('nav ul').getBoundingClientRect();return a.left>=u.left-1&&a.right<=u.right+1&&document.querySelectorAll('nav li a')[${i}].classList.contains('on')`); if (!l) weg.push(i + 1); if (liste === erst) { await js('history.back();return 1'); await warte(900); } }
    h.info(`Abstand zuerst: ${erst} | nach Zurück: ${dann}`); if ([...erst, ...dann].some(d => d < -1 || d > 150)) h.fehler('Sprung bleibt hängen'); if (weg.length) h.fehler('Punkt nicht markiert oder nicht im Bild: ' + weg); });
  await punkt('Leiste seitlich wischen, Seite bleibt stehen', async h => { await js(`scrollTo({top:900,behavior:'instant'});document.querySelector('nav ul').scrollLeft=0;return 1`); await warte(500); const r = await lage('nav ul'); oben = LOKAL ? 0 : unten - r.ih * r.d; const y = (oben + (r.o + r.u) / 2 * r.d) / H; const v = await js('scrollY'); await wisch(.8, y, .2, y, 250); await warte(1000); const n = await js(`return{x:document.querySelector('nav ul').scrollLeft,y:scrollY}`); if (n.x < 30) h.fehler('Leiste bewegt sich nicht'); if (Math.abs(n.y - v) > 3) h.fehler('Seite scrollt mit'); await h.bild('menue-gewischt'); });
  await punkt('Zurück-Taste nach einem Sprung', async h => { await auf('/'); await bisWahr(`!!document.getElementById('rsvp-form')`); await login(); await js(`scrollTo({top:700,behavior:'instant'});return 1`); await warte(600); const v = await js('scrollY'); await tipp(`(document.querySelectorAll('nav li a')[2])`, {mitte: false}); await warte(2300); const m = await js('scrollY'); await taste('BACK'); await warte(2500); const n = await js(`return{y:scrollY,da:!!document.getElementById('rsvp-form'),u:location.pathname+location.hash}`); h.info(`vorher ${v | 0}, Sprung ${m | 0}, zurück ${n.y | 0}`); if (!n.da) { h.fehler('Seite ist nach „Zurück“ weg (' + n.u + ')'); await h.bild('menue-zurueck'); } else if (Math.abs(n.y - v) > 80) h.fehler('landet nicht an der alten Stelle'); });
  await punkt('schnelles Wischen: Leiste bleibt oben', async h => { if (!await js(`!!document.getElementById('rsvp-form')`)) await login(); await js(`scrollTo({top:300,behavior:'instant'});return 1`); await js(`window.__n=[];const n=document.querySelector('nav');(function f(){__n.push(n.getBoundingClientRect().top);if(__n.length<900)requestAnimationFrame(f)})();return 1`); for (let i = 0; i < 4; i++) await wisch(.5, .8, .5, .2, 90); await h.bild('schnell-runter'); for (let i = 0; i < 3; i++) await wisch(.5, .3, .5, .85, 90); await warte(1500); const m = await js(`return{n:Math.max(...__n.map(Math.abs)),z:__n.length}`); if (m.n > 1.5) h.fehler(`Leiste wandert bis ${m.n.toFixed(1)}px`); h.info(m.z + ' Einzelbilder gemessen'); await h.bild('schnell-hoch'); });
}
const FOTO = `(document.querySelectorAll('#g2 [data-gross]')[0])`, LB = `!document.getElementById('g5lb').hidden`;
// Nur auf Zuruf (NUR=diagnose): Warum bleibt der Sprung bei sichtbarer Adressleiste in Chrome 124 stehen?
async function gruppeDiagnose() {
  gruppe = 'Diagnose'; await login();
  const spion = `if(!window.__sp){window.__sp=[];const z=()=>Math.round(performance.now()-__t0);for(const e of['touchstart','touchend','touchcancel','pointercancel','click','scrollend','popstate','hashchange','resize'])addEventListener(e,x=>__sp.push(z()+' '+e+(e==='scrollend'?':'+x.target.nodeName:'')+(e==='resize'?':'+innerHeight:'')),true);visualViewport.addEventListener('resize',()=>__sp.push(z()+' vv:'+Math.round(visualViewport.height)));let ly=-1,lf=0;(function f(){const t=z();if(t-lf>150)__sp.push('Lücke '+lf+'–'+t);lf=t;if(scrollY!==ly&&(ly===0||scrollY===0||ly<0))__sp.push(t+' y='+Math.round(scrollY));ly=scrollY;requestAnimationFrame(f)})();for(const n of['scrollTo','scrollIntoView']){const o=Element.prototype[n];Element.prototype[n]=function(...a){__sp.push(z()+' '+n+' '+this.tagName);return o.apply(this,a)}}}`;
  const faelle = {'Tippen nach 0,3 s': [300, 1, ''], 'Tippen nach 2 s': [2000, 1, ''], 'click() nach 0,3 s': [300, 0, ''], 'Tippen nach 0,3 s, Leiste nicht rollbar': [300, 1, `document.querySelector('nav ul').style.overflowX='hidden'`], 'Tippen nach 0,3 s, ohne Deckel': [300, 1, `document.getElementById('deckel').remove()`], 'Tippen nach 0,3 s, mit Nachhilfe': [300, 1, `document.querySelectorAll('nav li a').forEach(a=>a.addEventListener('click',()=>{const z=document.querySelector(a.hash),y=scrollY;setTimeout(()=>{if(Math.abs(scrollY-y)<4){__sp.push('Nachhilfe');z.scrollIntoView({behavior:'instant'})}},450)}))`]};
  for (const [name, [vor, echt, um]] of Object.entries(faelle)) if (!process.env.PUNKT || new RegExp(process.env.PUNKT).test(name)) await einPunkt(name, async h => {
    await login(); await js(`window.__t0=performance.now();${spion};${um};return 1`); const aus = []; let gezeigt = 0;
    for (const i of [0, 1, 2, 3, 3, 2, 1, 0, 3, 1]) {
      await js(`scrollTo({top:0,behavior:'instant'});document.querySelector('nav ul').scrollLeft=0;return 1`); await warte(vor); await js(`__sp.length=0;__t0=performance.now();return 1`);
      if (echt) await tipp(`(document.querySelectorAll('nav li a')[${i}])`, {mitte: false}); else await js(`document.querySelectorAll('nav li a')[${i}].click();return 1`);
      await warte(2300); const d = await js(`const a=document.querySelectorAll('nav li a')[${i}];return{d:Math.round(document.querySelector(a.hash+' h2').getBoundingClientRect().top-document.querySelector('nav').getBoundingClientRect().bottom),l:__sp.join(' · ')}`);
      aus.push(d.d); if ((d.d > 150 || d.d < -1) && gezeigt++ < 2) { log(`${name} Punkt ${i + 1}: ${d.l}`); await h.bild('diagnose-' + Object.keys(faelle).indexOf(name) + '-' + i); } else if (aus.length < 3) log(`${name} Punkt ${i + 1} gut: ${d.l}`); }
    h.info('Abstand: ' + aus); if (aus.some(d => d > 150 || d < -1)) h.fehler(`${aus.filter(d => d > 150 || d < -1).length} von ${aus.length} hängen`); });
}
async function gruppeFotos() {
  gruppe = 'Fotos'; await login();
  await punkt('Fotoreihe wischen', async h => { if (!LOKAL) await bilder(); await js(`document.getElementById('g2').scrollIntoView({block:'center',behavior:'instant'});return 1`); await warte(2500);
    const c = `const d=[...document.getElementById('g2d').children],g=document.getElementById('g2'),f=g.children[d.findIndex(x=>x.classList.contains('active'))];return{i:d.findIndex(x=>x.classList.contains('active'))+1,y:scrollY,schief:Math.abs(f.offsetLeft-(g.clientWidth-f.offsetWidth)/2-g.scrollLeft)}`;
    const reihe = [], y0 = (await js(c)).y; reihe.push((await js(c)).i);
    for (const [von, nach] of [[.8, .3], [.8, .3], [.3, .8], [.8, .3], [.3, .8]]) { const r = await lage('#g2'); if (!LOKAL) oben = unten - r.ih * r.d; const y = (oben + (r.o + r.u) / 2 * r.d) / H; await wisch(von, y, nach, y, 450); await warte(1600); const n = await js(c), alt = reihe.at(-1); reihe.push(n.i); if (von > nach ? n.i <= alt : n.i >= alt) h.fehler(`Wischen ohne Wirkung (${alt} → ${n.i})`); else if (Math.abs(n.i - alt) > 1) h.fehler(`überspringt Fotos (${alt} → ${n.i})`); if (n.schief > 12) h.fehler(`rastet nicht ein (${n.schief | 0}px)`); if (Math.abs(n.y - y0) > 3) h.fehler('Seite scrollt beim seitlichen Wischen mit'); }
    h.info('Stationen ' + reihe.join(' → ')); const v = await js('scrollY'); await wisch(.5, .6, .5, .4, 400); await warte(1500); if (Math.abs(await js('scrollY') - v) < 60) h.fehler('Hochwischen auf dem Foto scrollt die Seite nicht'); await h.bild('fotos-reihe'); });
  await punkt('Fotoreihe: kräftig wischen, je Wischer ein Foto', async h => { await js(`document.getElementById('g2').scrollIntoView({block:'center',behavior:'instant'});document.getElementById('g2').scrollTo({left:0,behavior:'instant'});return 1`); await warte(2500); const c = `const d=[...document.getElementById('g2d').children];return d.findIndex(x=>x.classList.contains('active'))+1`; const reihe = [await js(c)]; for (let k = 0; k < 4; k++) { const r = await lage('#g2'); if (!LOKAL) oben = unten - r.ih * r.d; const y = (oben + (r.o + r.u) / 2 * r.d) / H; await wisch(.85, y, .15, y, 120); await warte(1700); reihe.push(await js(c)); } h.info('Stationen ' + reihe.join(' → ')); if (reihe.some((n, k) => k && n - reihe[k - 1] !== 1)) h.fehler('nicht genau ein Foto je Wischer'); });
  await punkt('Fotoreihe: schnell nacheinander wischen, dann Pfeil und Punkte', async h => { await js(`document.getElementById('g2').scrollIntoView({block:'center',behavior:'instant'});document.getElementById('g2').scrollTo({left:0,behavior:'instant'});return 1`); await warte(2500);
    const c = `const g=document.getElementById('g2'),d=[...document.getElementById('g2d').children],i=d.findIndex(x=>x.classList.contains('active')),f=g.children[i];return{i:i+1,schief:Math.abs(f.offsetLeft-(g.clientWidth-f.offsetWidth)/2-g.scrollLeft)|0}`; await js(`window.__k=[];addEventListener('click',e=>__k.push((e.target.className||e.target.tagName)+'@'+(document.querySelector('#g2').scrollLeft|0)),true);const g=document.getElementById('g2');window.__s=[];g.addEventListener('scrollend',()=>__s.push(g.scrollLeft|0));return 1`); const wo = async () => { const r = await lage('#g2'); if (!LOKAL) oben = unten - r.ih * r.d; return (oben + (r.o + r.u) / 2 * r.d) / H; };
    const y = await wo(); for (let k = 0; k < 3; k++) await wisch(.85, y, .15, y, 120); await warte(2000); const a = await js(c); if (a.i < 2 || a.i > 4) h.fehler(`drei schnelle Wischer: 1 → ${a.i}`); if (a.schief > 12) h.fehler(`rastet nicht ein (${a.schief}px)`);
    await wisch(.85, y, .15, y, 120); await warte(400); await tipp('.g2-p.r', {mitte: false}); await warte(2000); const b = await js(c); if (b.i <= a.i || b.i > a.i + 2 || b.schief > 12) h.fehler(`Pfeil direkt nach dem Wischen: ${a.i} → ${b.i}, ${b.schief}px daneben`);
    await wisch(.15, y, .85, y, 120); await warte(400); await tipp(`(document.getElementById('g2d').children[7])`, {mitte: false}); await warte(2500); const d = await js(c); if (d.i !== 8 || d.schief > 12) h.fehler(`Punkt 8 direkt nach dem Wischen: landet auf ${d.i}, ${d.schief}px daneben`);
    h.info(`Stationen 1 → ${a.i} (drei Wischer) → ${b.i} (Wischer + Pfeil) → ${d.i} (Punkt 8) | Klicks: ${await js('__k.join(", ")')} | Rollenden: ${await js('__s.join(", ")')}`); await h.bild('fotos-schnell'); });
  await punkt('Foto öffnen, Seite dahinter bleibt stehen, mit × schließen', async h => { await js(`document.getElementById('g2').scrollIntoView({block:'center',behavior:'instant'});const g=document.getElementById('g2'),k=g.children[1];g.scrollTo({left:k.offsetLeft-(g.clientWidth-k.offsetWidth)/2,behavior:'instant'});return 1`); await warte(1200); const w = await js(`return[...document.querySelectorAll('#g2 [data-gross]')].findIndex(e=>{const r=e.getBoundingClientRect();return r.left>=0&&r.right<=innerWidth})`); const F = `(document.querySelectorAll('#g2 [data-gross]')[${Math.max(0, w)}])`; await tipp(F); if (!await bisWahr(LB, 3000)) return h.fehler('öffnet sich nicht'); if (!await bisWahr(`document.querySelector('#g5lb img').naturalWidth>0`, 6000)) h.fehler('Bild lädt nicht'); await warte(500); await h.bild('foto-gross'); const r = await js(`const i=document.querySelector('#g5lb img').getBoundingClientRect();return{l:i.left,r:i.right,o:i.top,u:i.bottom,w:innerWidth,h:innerHeight,y:scrollY}`); if (r.l < -1 || r.r > r.w + 1 || r.o < -1 || r.u > r.h + 1) h.fehler('Foto ragt aus dem Bild'); await wisch(.5, .7, .5, .3, 250); await warte(900); const y = await js('scrollY'); if (Math.abs(y - r.y) > 3) h.fehler(`Seite dahinter scrollt ${Math.abs(y - r.y) | 0}px`); if (!await js(LB)) h.info('Wischen schließt das Foto'); else { await tipp('#g5lb button', {mitte: false}); await warte(600); if (await js(LB)) h.fehler('× schließt nicht'); } if (Math.abs(await js('scrollY') - r.y) > 3) h.fehler('Position nach dem Schließen verändert'); });
  await punkt('Foto mit der Zurück-Taste schließen', async h => { await js(`document.getElementById('g2').scrollIntoView({block:'center',behavior:'instant'});const g=document.getElementById('g2'),k=g.children[1];g.scrollTo({left:k.offsetLeft-(g.clientWidth-k.offsetWidth)/2,behavior:'instant'});return 1`); await warte(1200); const w = await js(`return[...document.querySelectorAll('#g2 [data-gross]')].findIndex(e=>{const r=e.getBoundingClientRect();return r.left>=0&&r.right<=innerWidth})`); await tipp(`(document.querySelectorAll('#g2 [data-gross]')[${Math.max(0, w)}])`); if (!await bisWahr(LB, 3000)) return h.fehler('öffnet sich nicht'); await warte(800); await taste('BACK'); await warte(2500); const n = await js(`return{da:!!document.getElementById('g5lb'),zu:!document.getElementById('g5lb')||document.getElementById('g5lb').hidden,u:location.pathname}`).catch(() => ({da: false, u: 'Chrome verlassen'})); await h.bild('foto-zurueck'); if (!n.da) h.fehler(`„Zurück“ verlässt die Einladung (${n.u}), statt nur das Foto zu schließen`); else if (!n.zu) h.fehler('Foto bleibt offen'); });
  await punkt('Zurück-Taste: Foto zweimal öffnen, danach normales Zurück', async h => { await login(); await js(`scrollTo({top:700,behavior:'instant'});return 1`); await tipp(`(document.querySelectorAll('nav li a')[2])`, {mitte: false}); await warte(2500);
    for (const wie of ['BACK', 'x', 'BACK']) { await tipp('.vip-foto'); if (!await bisWahr(LB, 3000)) return h.fehler('Foto öffnet sich nicht'); await warte(900); if (wie === 'x') await tipp('#g5lb button', {mitte: false}); else await taste('BACK'); await warte(1500); const n = await js(`return{da:!!document.getElementById('rsvp-form'),zu:document.getElementById('g5lb')?.hidden}`).catch(() => ({})); if (!n.da) return h.fehler(`verlässt die Einladung (${wie})`); if (!n.zu) h.fehler(`Foto bleibt offen (${wie})`); }
    await taste('BACK'); await warte(2000); const u = await js(`return location.pathname+location.hash+' '+(scrollY|0)`).catch(() => 'weg'); h.info('normales Zurück danach: ' + u); });
  await punkt('Foto im Ablauf (VIP-Pass) öffnen und schließen, auch quer', async h => { await login(); await tipp('.vip-foto'); if (!await bisWahr(LB, 3000)) return h.fehler('öffnet sich nicht'); await warte(1500); await h.bild('vip-gross'); await tipp('#g5lb button', {mitte: false}); await warte(500); if (await js(LB)) h.fehler('× schließt nicht'); await drehen(true); await tipp('.vip-foto'); await warte(1500); if (await js(LB)) { await h.bild('vip-quer'); const r = await js(`const i=document.querySelector('#g5lb img').getBoundingClientRect(),b=document.querySelector('#g5lb button').getBoundingClientRect();return{o:i.top,u:i.bottom,h:innerHeight,bo:b.top,bu:b.bottom}`); if (r.o < -1 || r.u > r.h + 1) h.fehler('quer: Foto ragt aus dem Bild'); if (r.bo < 0 || r.bu > r.h) h.fehler('quer: × nicht im Bild'); await tipp('#g5lb button', {mitte: false}); } else h.fehler('quer: öffnet sich nicht'); });
  await drehen(false);
}
async function gruppeFormular() {
  gruppe = 'Anmeldung ohne Link'; await login(); const ist = '(document.querySelector(`#yes-fields`))';
  await punkt('Name tippen, Ja antippen bei offener Tastatur', async h => { await js(`document.getElementById('rsvp').scrollIntoView({behavior:'instant'});return 1`); await warte(800); await feld(h, '#name', 'Test Person', 'Name'); await h.bild('formular-name'); await tipp('.choice label'); await warte(1500); if (await js(`document.getElementById('yes-fields').classList.contains('hidden')`)) h.fehler('„Ja“ wirkt nicht'); await h.bild('formular-ja'); });
  await punkt('Kind hinzufügen, Name, Alter, Allergien, Nachricht', async h => { await tastaturWeg(); await tipp('[data-step="1"][data-target="kinder"]'); await warte(500); if (await js(`document.getElementById('kinder').value`) !== '1') h.fehler('Plus-Knopf zählt nicht auf 1'); await feld(h, '#kindname-1', 'Kim', 'Kindername'); await feld(h, '#alter-1', '7', 'Alter'); await h.bild('formular-alter'); await feld(h, '#essen', 'Laktose', 'Allergien'); await feld(h, '#nachricht', 'Hallo Test', 'Nachricht'); await h.bild('formular-nachricht'); });
  await punkt('Tastatur schließen: kein Leerraum, Seite bleibt', async h => { if (LOKAL) return h.nicht('lokal'); const da = tastaturDa(); await tastaturWeg(); await warte(800); const r = await js(`return{v:visualViewport.height,i:innerHeight,o:visualViewport.offsetTop,n:document.querySelector('nav').getBoundingClientRect().top,da:!!document.getElementById('rsvp-form'),w:document.getElementById('nachricht').value}`); if (!da) h.info('Tastatur war schon zu'); if (Math.abs(r.v - r.i) > 2 || r.o > 1) h.fehler(`Leerraum: sichtbar ${r.v | 0} von ${r.i}`); if (Math.abs(r.n) > 1) h.fehler('Leiste verschoben'); if (r.w !== 'Hallo Test') h.fehler('Eingaben weg'); await h.bild('formular-tastatur-zu'); });
  await punkt('Senden: erst Fehler vom Server, dann erneut', async h => { gesendet = []; fehlerNoch = 1; await tipp('#submit-btn'); await warte(2500); let m = await js(`const e=document.getElementById('form-msg');return{k:e.className,n:document.getElementById('name').value}`); if (!/err/.test(m.k)) h.fehler('keine Fehlermeldung'); if (m.n !== 'Test Person') h.fehler('Eingaben nach Fehler weg'); const s = await sichtbar('#form-msg'); const zu = s.vo + s.vh - s.o; if (zu < 25) h.fehler('Fehlermeldung nicht im Bild'); else if (!s.ok) h.fehler(`Fehlermeldung nur teilweise im Bild (${zu | 0} von ${s.u - s.o | 0}px)`); await h.bild('formular-serverfehler'); await tipp('#submit-btn'); await warte(2500); m = await js(`document.getElementById('form-msg').className`); if (!/ok/.test(m)) h.fehler('kein Dank'); await h.bild('formular-danke'); const [a, b] = gesendet; if (gesendet.length !== 2) h.fehler(`${gesendet.length} statt 2 Sendungen`); else { if (a.anfrage_id !== b.anfrage_id) h.fehler('Kennung ändert sich bei gleichen Angaben'); const soll = {name: 'Test Person', teilnahme: 'Ja', kinder: '1', kinder_alter: 'Kim (7 J.)', essen: 'Laktose', nachricht: 'Hallo Test'}; for (const k in soll) if (b[k] !== soll[k]) h.fehler(`${k}: gesendet „${b[k]}“`); } });
}
async function gruppeLink() {
  gruppe = 'Persönlicher Link'; delete gast.TESTPAAR01.antwort; delete gast.TESTSOLO02.antwort;
  await punkt('Link öffnen, Willkommenskarte, schließen, wieder öffnen', async h => { await auf('/#TESTPAAR01', {frisch: true}); await h.bild('link-oeffnet'); if (!await bisWahr(`!!document.getElementById('gl-ov')`, 20000)) return h.fehler('Karte kommt nicht'); await warte(1500); await h.bild('link-karte'); const r = await js(`const k=document.querySelector('.gl-wk').getBoundingClientRect();return{l:k.left,r:k.right,o:k.top,u:k.bottom,w:innerWidth,h:innerHeight}`); if (r.l < 0 || r.r > r.w || r.o < 0 || r.u > r.h) h.fehler('Karte ragt aus dem Bild'); await tipp('.gl-ov .btn', {mitte: false}); await warte(1500); if (await js(`!!document.getElementById('gl-ov')`)) h.fehler('Karte schließt nicht'); await h.bild('link-start'); await tipp('#gl-knopf', {mitte: false}); await warte(1500); if (!await js(`!!document.getElementById('gl-ov')`)) h.fehler('Umschlag öffnet die Karte nicht'); });
  await punkt('Fehler vom Server: Meldung ganz im Bild, dann erneut senden', async h => { gesendet = []; fehlerNoch = 1; await auf('/#TESTPAAR01', {frisch: true}); if (!await bisWahr(`!!document.querySelector('.gl-pp')`, 20000)) return h.fehler('Formular kommt nicht'); await warte(1500); if (await js(`!!document.getElementById('gl-ov')`)) { await tipp('.gl-schliessen', {mitte: false}); await warte(1300); } await tipp('.choice label'); await warte(1700); await feld(h, '.gl-alter', '5', 'Alter'); await tastaturWeg(); await tipp('#submit-btn'); await warte(3000); if (!await js(`/err/.test(document.getElementById('form-msg').className)`)) h.fehler('keine Fehlermeldung'); const s = await sichtbar('#form-msg'); if (!s.ok) h.fehler(`Meldung nicht ganz im Bild (${s.o | 0}–${s.u | 0}, sichtbar bis ${s.vo + s.vh | 0})`); await h.bild('link-serverfehler'); await tipp('#submit-btn'); if (!await bisWahr(`!!document.querySelector('.gl-done')`, 9000)) h.fehler('keine Bestätigung nach erneutem Senden'); delete gast.TESTPAAR01.antwort; });
  await punkt('Karte beim ersten Besuch: Zurück ohne vorheriges Antippen', async h => { await auf('/#TESTPAAR01', {frisch: true}); if (!await bisWahr(`!!document.getElementById('gl-ov')`, 20000)) return h.fehler('Karte kommt nicht'); await warte(2000); await taste('BACK'); await warte(2500); const n = await js(`return{da:!!document.getElementById('rsvp-form'),k:!!document.getElementById('gl-ov')}`).catch(() => ({da: false})); h.info(!n.da ? 'verlässt die Einladung (bekannte Grenze älterer Browser)' : n.k ? 'Karte bleibt offen' : 'Karte schließt'); await auf('/#TESTPAAR01'); await bisWahr(`!!document.querySelector('.gl-pp')`, 20000); await warte(1500); if (await js(`!!document.getElementById('gl-ov')`)) { await tipp('.gl-ov .btn', {mitte: false}); await warte(1500); } await tipp('#gl-knopf', {mitte: false}); await warte(1500); });
  await punkt('Willkommenskarte mit der Zurück-Taste schließen', async h => { if (!await js(`!!document.getElementById('gl-ov')`)) return h.nicht('Karte war nicht offen'); await taste('BACK'); await warte(2500); const n = await js(`return{da:!!document.getElementById('rsvp-form'),k:!!document.getElementById('gl-ov'),u:location.pathname}`).catch(() => ({da: false, u: 'Chrome verlassen'})); await h.bild('link-karte-zurueck'); if (!n.da) h.fehler(`„Zurück“ verlässt die Einladung (${n.u})`); else if (n.k) h.fehler('Karte bleibt offen'); });
  await punkt('Familie: Alter des Kindes, Absenden, Antwort ändern', async h => { gesendet = []; await auf('/#TESTPAAR01'); if (!await bisWahr(`!!document.querySelector('.gl-pp')`, 20000)) return h.fehler('Formular kommt nicht'); await warte(1500); if (await js(`!!document.getElementById('gl-ov')`)) { await tipp('.gl-schliessen', {mitte: false}); await warte(1300); } await tipp('.choice label'); await warte(1700); await feld(h, '.gl-alter', '5', 'Alter'); await h.bild('link-alter'); await tastaturWeg(); if (!await js(`document.querySelectorAll('.gl-pp input[type=checkbox]')[2].checked`)) h.fehler('Antippen des Altersfelds nimmt das Häkchen weg'); await tipp('#submit-btn'); if (!await bisWahr(`!!document.querySelector('.gl-done')`, 9000)) h.fehler('keine Bestätigung'); await warte(1500); await h.bild('link-danke'); const g = gesendet[0]; if (!g || g.kommen !== 'Tina, Otto, Rita' || g.kinder_alter !== 'Rita (5 J.)') h.fehler('gesendet: ' + JSON.stringify(g || null).slice(0, 200)); if (await js(`!!document.getElementById('gl-aendern')`)) { await tipp('#gl-aendern'); await warte(1500); if (await js(`document.getElementById('rsvp-form').classList.contains('gl-weg')`)) h.fehler('„Antwort ändern“ öffnet das Formular nicht'); await h.bild('link-aendern'); } else h.fehler('Knopf „Antwort ändern“ fehlt'); });
  await punkt('Einzelgast mit Begleitung: Name fehlt, dann eintragen', async h => { gesendet = []; await auf('/#TESTSOLO02', {frisch: true}); if (!await bisWahr(`!!document.querySelector('.gl-pp')`, 20000)) return h.fehler('Formular kommt nicht'); await warte(1500); await tipp('.choice label'); await warte(1700); await tipp(`(document.querySelectorAll('.gl-pp .gl-ck')[1])`); await warte(900); if (!await js(`!!document.querySelector('.gl-begl').offsetWidth`)) return h.fehler('Namensfeld erscheint nicht'); await tipp('#submit-btn'); await warte(1500); if (gesendet.length) h.fehler('sendet ohne Namen'); await h.bild('link-begleitung-fehlt'); await feld(h, '.gl-begl', 'Alex Test', 'Begleitung'); await h.bild('link-begleitung'); await tastaturWeg(); await tipp('#submit-btn'); await bisWahr(`!!document.querySelector('.gl-done')`, 9000); await warte(1200); await h.bild('link-begleitung-danke'); if (gesendet[0]?.kommen !== 'Emil, Begleitung: Alex Test') h.fehler('gesendet: ' + gesendet[0]?.kommen); });
}
async function gruppeDarstellung() {
  gruppe = 'Darstellung'; await login();
  await punkt('ganze Seite: nichts zu breit, überall hell', async h => { const b = await breite(); if (b.sw > b.b || b.l.length) h.fehler(`zu breit (${b.sw}/${b.b}): ${b.l}`); if (b.abg.length) h.info('abgeschnittener Text: ' + b.abg); h.info(`Breite ${b.b}`); const n = await js(`document.querySelectorAll('section').length`); for (let i = 0; i < n; i++) { await js(`document.querySelectorAll('section')[${i}].scrollIntoView({behavior:'instant'});return 1`); await warte(1100); await h.bild(`abschnitt-${i + 1}`); const f = punktfarbe(B * .01 + 4, H * .25); if (f[0] < 215) h.fehler(`Abschnitt ${i + 1} dunkel: ${f}`); } });
  await punkt('Themen-Knöpfe bei Fragen, Aufklappen, Anrufen', async h => { await tipp('#faq-tab-3'); await warte(500); if (await js(`document.getElementById('faq-pane-3').hidden`)) h.fehler('Themen-Knopf wirkt nicht'); await tipp('details.klapp summary'); await warte(600); if (await js(`document.querySelector('details.klapp').open`)) h.fehler('klappt nicht zu'); await tipp('details.klapp summary'); if (LOKAL) return; await tipp(`(document.querySelector('a[href^="tel:"]'))`); await warte(3500); await h.bild('anrufen'); const f = sh('dumpsys window | grep mCurrentFocus'); h.info('nach „Anrufen“ offen: ' + (f.match(/ ([\w.]+)\//)?.[1] || f.trim().slice(0, 80))); if (/com.android.chrome/.test(f)) h.info('(Chrome fragt nach oder keine Telefon-App)'); await taste('BACK'); await warte(1500); sh('am start -n com.android.chrome/com.google.android.apps.chrome.Main'); await warte(1500); });
  await punkt('quer: Breite, Leiste, Drehen verliert keine Eingaben', async h => { await js(`document.getElementById('name').value='Bleibt';document.getElementById('orte').scrollIntoView({behavior:'instant'});return 1`); await drehen(true); await warte(500); const b = await breite(); if (b.sw > b.b || b.l.length) h.fehler(`zu breit (${b.sw}/${b.b}): ${b.l}`); await h.bild('quer'); await drehen(false); if (await js(`document.getElementById('name').value`) !== 'Bleibt') h.fehler('Eingabe weg'); });
}
async function gruppeGross() {
  gruppe = 'Große Schrift'; const basis = LOKAL ? 0 : +(sh('wm density').match(/(\d+)\s*$/) || [])[1];
  const faelle = [['Schrift 130 %', 'settings put system font_scale 1.3', 'settings put system font_scale 1.0', 412 / 1.3], ['Schrift 200 %', 'settings put system font_scale 2.0', 'settings put system font_scale 1.0', 206], ['Anzeige größte Stufe', `wm density ${Math.round(basis * 1.3)}`, 'wm density reset', 320], ['Schrift 130 % und größte Anzeige', `settings put system font_scale 1.3; wm density ${Math.round(basis * 1.3)}`, 'settings put system font_scale 1.0; wm density reset', 250]];
  for (const [n, an, ausB, w] of faelle) {
    await punkt(n, async h => {
      if (LOKAL) await cdp('Emulation.setDeviceMetricsOverride', {width: Math.round(w), height: 700, deviceScaleFactor: 1080 / w, mobile: true}); else { sh(an); await warte(2500); await chromeStart(); }
      const k = n.replace(/\W+/g, '');
      await auf('/', {frisch: true}); await h.bild(`gross-${k}-passwort`); let b = await breite(); if (b.l.length) h.fehler(`Passwortseite zu breit (${b.b}): ${b.l}`);
      await login(); const m = await js(`return{iw:innerWidth,d:devicePixelRatio,p:getComputedStyle(document.querySelector('#geschenke p')).fontSize,h:document.querySelector('#geschenke p').getBoundingClientRect().height}`); h.info(`Seite ${m.iw}px breit, dpr ${m.d}, Text ${m.p}`);
      b = await breite(); if (b.sw > b.b || b.l.length) h.fehler(`zu breit (${b.sw}/${b.b}): ${b.l}`); if (b.abg.length) h.info('abgeschnittener Text: ' + b.abg); await h.bild(`gross-${k}-start`);
      for (const s of ['geschichte', 'ablauf', 'rsvp', 'kontakt']) { await js(`document.getElementById('${s}').scrollIntoView({behavior:'instant'});return 1`); await warte(1000); await h.bild(`gross-${k}-${s}`); }
      await eichen(); await tipp('.choice label'); await warte(1500); await feld(h, '#essen', 'Nuss', 'Allergien'); await h.bild(`gross-${k}-tastatur`); await tastaturWeg(); });
    if (LOKAL) await cdp('Emulation.setDeviceMetricsOverride', {width: 412, height: 780, deviceScaleFactor: 2.625, mobile: true}); else { sh(ausB); await warte(2500); ablegen(); }
  }
  if (!LOKAL) await chromeStart();
}
async function gruppeDunkelExtra() {
  gruppe = 'Dunkelmodus';
  await punkt('Wechsel hell/dunkel bei offener Seite', async h => { await login(); await js(`document.getElementById('name').value='Bleibt';document.getElementById('rsvp').scrollIntoView({behavior:'instant'});return 1`); if (LOKAL) return h.nicht('lokal'); for (const m of ['no', 'yes']) { sh(`cmd uimode night ${m}`); await warte(3000); await h.bild('wechsel-' + (m === 'yes' ? 'dunkel' : 'hell')); if (punktfarbe(B * .01 + 4, H * .5)[0] < 215) h.fehler(`Seite dunkel nach Wechsel (${m})`); } if (await js(`document.getElementById('name').value`) !== 'Bleibt') h.fehler('Eingabe weg'); });
  await punkt('Chrome dunkelt Webseiten automatisch ab: Einladung bleibt hell', async h => { if (LOKAL) return h.nicht('lokal'); await chromeStart('--enable-features=WebContentsForceDark --blink-settings=forceDarkModeEnabled=true'); await auf('/kontrolle.html'); await h.bild('abdunkeln-kontrolle'); const k = punktfarbe(B * .5, H * .7); if (k[0] > 128) h.nicht(`Abdunkeln ließ sich nicht einschalten (Kontrollseite bleibt hell: ${k}). `); await auf('/', {frisch: true}); await h.bild('abdunkeln-passwort'); const p = punktfarbe(B * .03, H * .5); await login(); await js(`document.getElementById('rsvp').scrollIntoView({behavior:'instant'});return 1`); await warte(900); await h.bild('abdunkeln-seite'); const s = punktfarbe(B * .01 + 4, H * .5); if (p[0] < 215 || s[0] < 215) h.fehler(`wird abgedunkelt (Passwortseite ${p}, Seite ${s})`); h.info(`Kontrollseite ${k}`); await chromeStart(); });
}
// Startet Chrome und verbindet; bleibt Chrome im Hintergrund hängen, wird es neu gestartet statt aufzugeben.
async function chromeStart(mehr = '') {
  for (let n = 1; ; n++) {
    try { return await chromeEinmal(mehr); } catch (e) {
      log(`Chrome-Anlauf ${n}: ${e.message} · vorn: ${sh('dumpsys activity activities | grep -m1 -i ResumedActivity').trim().slice(0, 160)} · Chrome ${sh('pidof com.android.chrome').trim()}`);
      if (n >= 5) throw e;
      sh('input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; input keyevent KEYCODE_HOME'); await warte(15000);
    }
  }
}
async function chromeEinmal(mehr) {
  sh(`echo "_ --disable-fre --no-first-run --no-default-browser-check --disable-search-engine-choice-screen --enable-automation --disable-features=Translate,TranslateUI,TranslateMessageUI ${mehr}" > /data/local/tmp/chrome-command-line; chmod 644 /data/local/tmp/chrome-command-line`);
  for (let v = 1; v <= 6; v++) {
    sh('am force-stop com.android.chrome'); await warte(1500);
    const ziel = sh(`cmd package resolve-activity --brief -a android.intent.action.VIEW -d ${BASIS}/ -p com.android.chrome`).split('\n').map(z => z.trim()).find(z => /^com\.android\.chrome\//.test(z));
    const r = ziel ? sh(`am start -f 0x10000020 -a android.intent.action.VIEW -d '${BASIS}/kontrolle.html' -n '${ziel}' 2>&1`) : 'kein Ziel';
    await warte(8000); if (/Starting/.test(r) && !/Error/.test(r) && sh('pidof com.android.chrome').trim()) { log(`Chrome gestartet (${ziel}), Versuch ${v}`); break; }
    log(`Chrome-Start ${v} misslungen: ${ziel} ${r.trim().slice(0, 200)} · system_server ${sh('pidof system_server').trim()}`); await warte(12000);
  }
  if (!sh('pidof com.android.chrome').trim()) throw new Error('Chrome startet nicht');
  adb('reverse', 'tcp:8123', 'tcp:8123');
  for (let i = 0; i < 6 && dialogWeg(); i++) await warte(2500); await verbinden(); await cdp('Page.navigate', {url: BASIS + '/kontrolle.html'}); await warte(2000); await eichen();
}

// ---------- Ablauf ----------
let chrom;
if (LOKAL) { const {chromium} = (await import('node:module')).createRequire(import.meta.url)('playwright'); chrom = await chromium.launch({args: ['--remote-debugging-port=9333']}); const c = await chrom.newContext({viewport: {width: 412, height: 780}, isMobile: true, hasTouch: true, deviceScaleFactor: 2.625}); await c.newPage(); B = 1080; H = Math.round(780 * 2.625); await verbinden(); await auf('/kontrolle.html'); await eichen(); }
else {
  adb('reverse', 'tcp:8123', 'tcp:8123'); const g = sh('wm size').match(/(\d+)x(\d+)/); B = +g[1]; H = +g[2];
  await chromeStart(); try { await bild('00-start'); } catch (e) { log(e.message); } log('Weg für Bildschirmfotos: ' + scWeg); fs.writeFileSync(AUS + '/geraet.txt', `Android ${sh('getprop ro.build.version.release').trim()} (API ${sh('getprop ro.build.version.sdk').trim()}) ${sh('getprop ro.product.model').trim()}\nChrome ${(sh('dumpsys package com.android.chrome | grep versionName').match(/versionName=(\S+)/) || [])[1]}\nBildschirm ${B}x${H}, ${sh('wm density').trim()}\nBedienung ${sh('settings get secure navigation_mode').trim()} (0 = Knöpfe, 2 = Gesten)\n` + await js('navigator.userAgent') + '\n'); log(fs.readFileSync(AUS + '/geraet.txt', 'utf8').replace(/\n/g, ' · ')); ablegen();
}
await warmlaufen();
const nur = (process.env.NUR || '').split(',').filter(Boolean);
for (modus of (process.env.MODI || 'hell,dunkel').split(',')) {
  if (modus === 'dunkel') { if (LOKAL) await cdp('Emulation.setEmulatedMedia', {features: [{name: 'prefers-color-scheme', value: 'dark'}]}); else { sh('cmd uimode night yes'); await warte(3000); await chromeStart(); } }
  for (const [k, f] of Object.entries({passwort: gruppePasswort, menue: gruppeMenue, fotos: gruppeFotos, formular: gruppeFormular, link: gruppeLink, darstellung: gruppeDarstellung, gross: gruppeGross, dunkel: gruppeDunkelExtra, diagnose: gruppeDiagnose})) {
    if (k === 'diagnose' && !nur.includes(k)) continue;
    if (nur.length && !nur.includes(k)) continue; if (k === 'gross' && modus === 'dunkel' || k === 'dunkel' && modus === 'hell') continue;
    try { await f(); } catch (e) { log(`Gruppe ${k} abgebrochen: ${e.message}`); erg.push({modus, gruppe: k, name: 'Gruppe abgebrochen', status: 'Testproblem', text: String(e.message), bilder: []}); speichern(); quer = false; sh('settings put system user_rotation 0; settings put system font_scale 1.0; wm density reset'); try { LOKAL ? await verbinden() : await chromeStart(); } catch (x) { log('Neustart misslungen'); } }
    ablegen();
  }
}
fs.writeFileSync(AUS + '/fertig.txt', new Date().toISOString() + '\n'); if (letztes) fs.rmSync(letztes, {force: true}); log('FERTIG', erg.filter(e => e.status === 'bestanden').length, 'von', erg.length); process.exit(0);
