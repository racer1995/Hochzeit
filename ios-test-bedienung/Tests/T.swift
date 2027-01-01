import XCTest
import UIKit
final class T: XCTestCase {
  let s = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
  var m = "", notiz = "", nr = 0
  let modus = (ProcessInfo.processInfo.environment["MODUS"] ?? "ohne").lowercased()
  override func setUp() { continueAfterFailure = true; XCUIDevice.shared.orientation = .portrait }
  override func tearDown() { let a = XCTAttachment(string: notiz); a.name = "notiz-\(m)"; a.lifetime = .keepAlways; add(a) }
  func sag(_ t: String) { let f = DateFormatter(); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "HH:mm:ss"; notiz += f.string(from: Date()) + " " + t + "\n" }
  func bild(_ n: String) {
    nr += 1; let v = "\(m)-\(String(format: "%02d", nr))-\(n)"
    let sch = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: sch); a.name = v; a.lifetime = .keepAlways; add(a); sag("BILD \(v) oben \(farbe(sch, 0.30, 0.004)) mitte \(farbe(sch, 0.30, 0.5))")
  }
  func farbe(_ b: XCUIScreenshot, _ x: Double, _ y: Double) -> [Int] {
    guard let c = b.image.cgImage, let p = c.cropping(to: CGRect(x: Int(Double(c.width) * x), y: Int(Double(c.height) * y), width: 1, height: 1)) else { return [] }
    var d = [UInt8](repeating: 0, count: 4)
    d.withUnsafeMutableBytes { z in
      CGContext(data: z.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(p, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    return d[0..<3].map { Int($0) }
  }
  // Beweis fuer den adaptiven Modus: light.html ist eine helle Seite ohne Dunkelfassung, Safari zeigt sie nur dann dunkel
  static var adaptivAn = false
  func hellseiteDunkel() -> Bool { let f = farbe(XCUIScreen.main.screenshot(), 0.30, 0.5); sag("light.html Mitte \(f)"); return !f.isEmpty && f.max()! < 90 }
  func adaptiv() -> Bool {
    for v in 1...3 {
      auf("light.html"); if hellseiteDunkel() { sag("ADAPTIV BEWIESEN"); return true }
      let k = s.buttons["Try Adaptive Dark Mode"].firstMatch
      if k.waitForExistence(timeout: 8) { bild("angebot-\(v)"); k.tap() } else { sag("KEIN ANGEBOT \(v)"); auf("seite.html?leer", 2); continue }
      let t = s.buttons["Try"].firstMatch; if t.waitForExistence(timeout: 6) { t.tap() }
      sleep(4); p(0.904, 0.103).tap(); sleep(3); bild("nach-einschalten-\(v)")
    }
    auf("light.html"); let d = hellseiteDunkel(); sag(d ? "ADAPTIV BEWIESEN" : "ADAPTIV NICHT AN"); return d
  }
  func auf(_ n: String, _ w: UInt32 = 5) {
    // Der erste Aufruf nach dem Start dauert manchmal lange: warten, sonst einmal neu öffnen.
    let u = URL(string: "http://localhost:8133/\(n)")!; s.open(u)
    if !s.webViews.firstMatch.waitForExistence(timeout: 20) { sag("LANGSAM, neu: " + n); s.open(u); _ = s.webViews.firstMatch.waitForExistence(timeout: 30) }
    sleep(w); sag("AUF " + n) }
  func punkt(_ i: Int) {
    let e = el("Punkt \(i)")
    for _ in 0..<3 {
      if e.waitForExistence(timeout: 3), e.frame.midX > s.frame.width - 50 { tippe(el("Menue rechts"), "Menue rechts"); sleep(1) }
      else if e.exists, e.frame.midX < 50, el("Menue links").exists { tippe(el("Menue links"), "Menue links"); sleep(1) } else { break }
    }
    tippe(e, "Punkt \(i)"); sleep(2)
  }
  func p(_ x: Double, _ y: Double) -> XCUICoordinate { s.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
  func zieh(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
    p(x1, y1).press(forDuration: 0.03, thenDragTo: p(x2, y2), withVelocity: .default, thenHoldForDuration: 0.0); sleep(1); sag("ZIEH \(x1),\(y1) -> \(x2),\(y2)")
  }
  func el(_ l: String) -> XCUIElement { s.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", l)).firstMatch }
  func anf(_ l: String) -> XCUIElement { s.webViews.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", l)).firstMatch }
  @discardableResult func tippe(_ e: XCUIElement, _ n: String, holen: Bool = false, unten: Double = 0.86) -> Bool {
    if !e.waitForExistence(timeout: 4) { sag("FEHLT " + n); return false }
    if holen {
      let h = Double(s.frame.height)
      for _ in 0..<10 {
        let y = Double(e.frame.midY) / h
        if y > 0.20 && y < unten { break }
        if y <= 0.20 { zieh(0.03, 0.35, 0.03, min(0.80, 0.35 + max(0.08, 0.30 - y))) } else { let u = min(unten - 0.05, 0.75); zieh(0.03, u, 0.03, max(0.17, u - max(0.08, y - unten + 0.12))) }
      }
    }
    let f = e.frame, g = s.frame
    if f.midY < 0 || f.midY > g.height || f.midX < 0 || f.midX > g.width { sag("AUSSERHALB \(n) \(f)"); return false }
    s.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX - g.minX, dy: f.midY - g.minY)).tap(); sag("TIPP \(n) \(Int(f.midX)),\(Int(f.midY))"); return true
  }
  func weg() {
    for b in ["Continue", "Not Now", "Never for This Website"] { let k = s.buttons[b].firstMatch; if k.exists { k.tap(); sag("WEG " + b); sleep(1) } }
  }
  func tastaturDa() -> Bool { s.keyboards.firstMatch.exists }
  func bereit() { sleep(1); weg(); if s.descendants(matching: .staticText).matching(NSPredicate(format: "label BEGINSWITH 'Speed up'")).firstMatch.exists { p(0.5, 0.945).tap(); sleep(1); sag("Hinweis weggetippt") }; sag("Tastatur da: \(tastaturDa())") }
  func taste(_ t: String) { if s.keyboards.firstMatch.waitForExistence(timeout: 4) { s.typeText(t); sag("TEXT " + t.prefix(12).replacingOccurrences(of: "\n", with: "RETURN")) } else { sag("KEINE TASTATUR fuer " + t.prefix(8)) } }
  func tastaturZu() {
    if !tastaturDa() { sag("Tastatur war schon zu"); return }
    for b in ["Done", "selected", "checkmark"] { let k = s.buttons[b].firstMatch; if k.exists { k.tap(); sleep(2); sag("ZU mit \(b), Tastatur da: \(tastaturDa())"); if !tastaturDa() { return } } }
    let y = s.keyboards.firstMatch.frame.minY
    for d in [35.0, 80.0, 20.0] { if tastaturDa() { s.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 359, dy: Double(y) - d)).tap(); sleep(2); sag("ZU per Punkt \(Int(y))-\(Int(d)), Tastatur da: \(tastaturDa())") } }
  }
  func start() throws {
    if modus == "adaptiv", nummerNull == false, !T.adaptivAn { throw XCTSkip("adaptiv nicht an") }
    s.launch(); sleep(4); let x = s.buttons["Close"].firstMatch; if x.exists { x.tap() }
    if modus == "adaptiv", nummerNull == false { T.adaptivAn = adaptiv(); if !T.adaptivAn { XCTFail("adaptiv nicht mehr an"); throw XCTSkip("adaptiv nicht an") } }
  }
  var nummerNull = false

  func formular() {
    auf("seite.html?gast&zu&f"); tippe(el("Punkt 4"), "Punkt 4"); sleep(2); bild("form-sprung")
    zieh(0.03, 0.75, 0.03, 0.70); let r = el("Senden").frame; sag("Senden bei \(Int(r.minY))-\(Int(r.maxY))"); if r.maxY < 780 { tippe(el("Senden"), "Senden unten"); sleep(1); bild("form-leer-unten") }
    tippe(el("Senden"), "Senden", holen: true); sleep(1); bild("form-leer")
    tippe(el("Ja A"), "Ja A", holen: true); sleep(2); bild("form-ja")
    tippe(el("Feld Essen"), "Feld Essen", holen: true); bereit(); bild("tastatur-auf")
    taste("Test"); zieh(0.03, 0.45, 0.03, 0.20); bild("tastatur-gescrollt")
    zieh(0.03, 0.45, 0.03, 0.20); bild("tastatur-gescrollt2")
    let nx = s.buttons["Next"].firstMatch
    if !tippe(el("Feld Text"), "Feld Text", holen: true, unten: 0.50), nx.exists { nx.tap(); sag("NEXT") }
    sleep(1); if !tastaturDa() { sag("TASTATUR ZU nach erstem Tipp in Feld Text"); bild("feld2-erster-tipp"); tippe(el("Feld Text"), "Feld Text zum zweiten", holen: true, unten: 0.50) }
    bereit(); bild("feld2"); taste(String(repeating: "Langer Text hier. ", count: 9)); sleep(1); bild("langer-text")
    for _ in 0..<3 { zieh(0.03, 0.45, 0.03, 0.18) }; bild("tastatur-senden-erreichbar")
    tastaturZu(); bild("tastatur-zu")
    tippe(el("Senden"), "Senden", holen: true); sleep(2); bild("fehler-alter")
    if !s.keyboards.firstMatch.exists { sag("nach Fehler keine Tastatur"); tippe(s.webViews.textFields.matching(NSPredicate(format: "label CONTAINS 'Kind D'")).firstMatch, "Alter", holen: true, unten: 0.5); bereit() }
    taste("3"); bild("alter"); tastaturZu()
    tippe(anf("Alterstext"), "Alterstext", holen: true); sleep(1); bild("alterstext-angetippt")
    tippe(el("Kind D"), "Kind D", holen: true); sleep(1); bild("kind-wieder")
    tippe(el("Feld Essen"), "Feld Essen", holen: true); bereit(); taste("\n"); sleep(4); bild("return-im-textfeld")
  }
  // Brief-Animation beim Senden: Lage des Kastens notieren
  func lage(_ n: String) { let e = el(n), g = s.frame; if e.waitForExistence(timeout: 3), let b = try? e.snapshot() { let f = b.frame; sag("LAGE \(n) \(Int(f.minY))-\(Int(f.maxY)) von \(Int(g.height)) \(f.minY > 100 && f.maxY < g.height ? "im Bild" : "NICHT IM BILD")") } else { sag("FEHLT \(n)") } }
  func warteAuf(_ n: String, _ z: Double) { let t0 = Date(); let da = el(n).waitForExistence(timeout: z); sag("\(da ? "DA" : "KOMMT NICHT") \(n) nach \(Int(Date().timeIntervalSince(t0))) s") }
  func senden() {
    // 1 Zusage, ein Aussetzer: Seite wiederholt von selbst
    auf("seite.html?gast&zu&r1&abriss=1"); punkt(4); tippe(el("Ja A"), "Ja A", holen: true); sleep(2)
    tippe(s.webViews.textFields.matching(NSPredicate(format: "label CONTAINS 'Kind D'")).firstMatch, "Alter", holen: true, unten: 0.5); bereit(); taste("3"); tastaturZu()
    tippe(el("Senden"), "Senden", holen: true); sleep(1); lage("Sendet"); bild("reise-1"); sag("Tastatur da: \(tastaturDa())"); sleep(1); bild("reise-2"); sleep(3); bild("reise-3"); sleep(6); bild("reise-danke")
    // 2 Absage, alles bricht ab: Hinweis, dann noch einmal
    auf("seite.html?gast&zu&r2&abriss=3"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2); tippe(el("Senden"), "Senden", holen: true); sleep(3); bild("reise-ab-1"); warteAuf("Nochmal", 30); sleep(2); lage("Hinweis Kasten"); lage("Nochmal"); bild("reise-hinweis")
    tippe(el("Nochmal"), "Nochmal"); sleep(1); bild("reise-nochmal"); sleep(5); bild("reise-ab-danke")
    // 3 lange Wartezeit mit App-Wechsel
    auf("seite.html?gast&zu&r3&lang=14"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2); tippe(el("Senden"), "Senden", holen: true); sleep(3); bild("reise-lang-3s"); XCUIDevice.shared.press(.home); sleep(4); s.activate(); sleep(2); bild("reise-nach-wechsel"); sleep(10); bild("reise-lang-danke")
    // 4 ohne Link, Absenden mit Return bei offener Tastatur
    auf("seite.html?leer&r4&abriss=3"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2); tippe(el("Feld Name"), "Feld Name", holen: true, unten: 0.5); bereit(); taste("Test Person\n"); sleep(2); lage("Sendet"); sag("Tastatur da: \(tastaturDa())"); bild("reise-ohne-1"); warteAuf("Nochmal", 30); sleep(2); lage("Hinweis Kasten"); lage("Nochmal"); bild("reise-ohne-hinweis"); tippe(el("Nochmal"), "Nochmal"); sleep(6); bild("reise-ohne-danke")
    // quer
    auf("seite.html?gast&zu&r5&lang=8"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2); tippe(el("Senden"), "Senden", holen: true); sleep(2); XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); bild("reise-quer"); XCUIDevice.shared.orientation = .portrait; sleep(6); bild("reise-quer-danke")
  }
  // Sende-Animation ganz im Bild (PR 112). Die Seite schreibt „Kasten ab <ms> raus <n> jetzt <oben> <unten>“ (ab -1 = nie ganz zu sehen)
  func ganz(_ wo: String) {
    let e = anf("Kasten ab"); guard e.waitForExistence(timeout: 5), let b = try? e.snapshot() else { sag("FALSCH Kasten \(wo): keine Angabe lesbar"); return }
    let w = b.label.split(separator: " ").compactMap { Int($0) }; let gut = w.count == 4 && w[0] >= 0 && w[0] <= 2000 && w[1] == 0
    sag("\(gut ? "OK" : "FALSCH") Kasten \(wo): \(b.label)")
  }
  func kasten() {
    // 1 Knopf halb unter der Menüleiste
    auf("seite.html?gast&zu&k1&lang=6&kasten"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2)
    let k = el("Senden"), h = Double(s.frame.height), leiste = Double(el("Punkt 4").frame.maxY)
    for _ in 0..<12 { let weg = Double(k.frame.midY) - leiste; if abs(weg) < 9 { break }; let d = max(-0.35, min(0.35, weg / h)); p(0.03, 0.6).press(forDuration: 0.05, thenDragTo: p(0.03, 0.6 - d), withVelocity: .slow, thenHoldForDuration: 0.4); sleep(1) }
    let f = k.frame; sag("Knopf \(Int(f.minY))-\(Int(f.maxY)), Leiste bis \(Int(leiste))"); bild("kasten-halb-vorher")
    s.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX, dy: f.maxY - 7)).tap(); sleep(2); bild("kasten-halb"); sleep(2); ganz("Knopf halb unter der Leiste"); sleep(4)
    // 2 Absenden mit offener Tastatur
    auf("seite.html?gast&zu&k2&lang=6&kasten"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2); tippe(el("Feld Text"), "Feld Text", holen: true, unten: 0.5); bereit(); taste("Test")
    tippe(el("Senden"), "Senden bei offener Tastatur", holen: true, unten: 0.5); sag("Tastatur da: \(tastaturDa())"); sleep(1); bild("kasten-tastatur-1"); sleep(2); bild("kasten-tastatur-2"); ganz("Tastatur offen"); sleep(4)
    // 3 Drehen während des Sendens, hin und zurück
    auf("seite.html?gast&zu&k3&lang=14&kasten"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2); tippe(el("Senden"), "Senden", holen: true); sleep(2); ganz("vor dem Drehen")
    XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); bild("kasten-quer"); ganz("quer"); XCUIDevice.shared.orientation = .portrait; sleep(3); bild("kasten-wieder-hoch"); ganz("wieder hoch"); sleep(6)
  }
  // Personenzeile, Meldungen und du/ihr (PR 92). Erwartete Texte sind Platzhalter, Wortlaut prüft der allgemeine Test.
  func text(_ t: String) -> XCUIElement { s.webViews.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", t)).firstMatch }
  func person(_ n: String) { let q = s.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", n)); if q.firstMatch.waitForExistence(timeout: 3) { tippe(q.element(boundBy: max(0, q.count - 1)), n, holen: true) } else { tippe(anf(n), n, holen: true) }; sleep(1) }
  func soll(_ t: String, _ wo: String) { let da = text(t).waitForExistence(timeout: 4); sag("\(da ? "OK" : "FALSCH") \(wo): \(t)"); if da, let b = try? text(t).snapshot() { let f = b.frame; if f.minY < 100 || f.maxY > s.frame.height { sag("NICHT IM BILD \(t) \(Int(f.minY))-\(Int(f.maxY))") } } }
  func personen() {
    auf("seite.html?gast&zu&p1"); punkt(4); tippe(el("Ja A"), "Ja A", holen: true); sleep(2)
    soll("4 Personen kommen: 2 Erwachsene, 2 Kinder", "alle"); bild("personen-alle")
    for n in ["Gast A", "Gast B", "Kind D"] { person(n) }
    soll("1 Person kommt: 0 Erwachsene, 1 Kind", "nur ein Kind"); person("Kind C"); soll("Summe leer", "niemand")
    tippe(el("Senden"), "Senden", holen: true); sleep(2); soll("Fehler niemand", "Meldung niemand"); bild("personen-niemand")
    person("Gast A"); soll("1 Person kommt: 1 Erwachsene, 0 Kinder", "eine Person, Liebe"); person("Gast B"); person("Gast A"); soll("1 Person kommt: 1 Erwachsener, 0 Kinder", "eine Person, Lieber"); bild("personen-eine-b"); person("Gast B"); person("Gast A"); bild("personen-eine")
    tippe(el("Senden"), "Senden", holen: true); sleep(5); soll("Danke Gast A", "Bestätigung mit Namen"); bild("personen-eine-danke")
    tippe(el("Aendern"), "Aendern", holen: true); sleep(2); soll("Frage ihr", "Anrede beim Ändern")
    auf("seite.html?gast&zu&solo=1&p2"); punkt(4); soll("Frage du", "Einzelgast"); tippe(el("Ja A"), "Ja A", holen: true); sleep(2); soll("1 Person kommt: 1 Erwachsene", "Einzelgast allein"); bild("solo-allein")
    person("Gast A"); person("xxx xxxxxx xxxx xxxxxxxxxx xxx"); soll("1 Person kommt: 1 erwachsene Person", "nur Begleitung"); tippe(el("Senden"), "Senden", holen: true); sleep(2); soll("Fehler Begleitung", "Meldung nur Begleitung"); bild("solo-nur-begleitung")
    person("Gast A"); soll("2 Personen kommen: 2 Erwachsene", "zusammen"); person("xxx xxxxxx xxxx xxxxxxxxxx xxx"); tippe(el("Senden"), "Senden", holen: true); sleep(5); soll("Danke du", "Bestätigung Einzelgast"); bild("solo-danke")
    tippe(el("Aendern"), "Aendern", holen: true); sleep(2); soll("Frage du", "Einzelgast ändert, weiter du"); bild("solo-aendern")
  }
  // Helfer-Anmeldung im Gästedesign (PR 102)
  func helfer() {
    auf("seite.html?gast&zu&helfer=1&halt&h1"); punkt(4); sleep(1); bild("helfer-leer"); sag("\(el("Ja A").exists ? "FALSCH" : "OK") Helfer ohne Zu- und Absage")
    tippe(el("Senden H"), "Senden H", holen: true); lage("Sendet"); bild("helfer-sendet"); warteAuf("Fertig", 15); sleep(1); bild("herz-helfer"); sleep(8)
    soll("keine", "leeres Feld heißt keine"); bild("helfer-uebersicht")
    tippe(el("Aendern"), "Aendern", holen: true); sleep(2); tippe(el("Feld H"), "Feld H", holen: true, unten: 0.5); bereit(); taste("Verworfen"); bild("helfer-tastatur"); tastaturZu()
    tippe(el("Abbrechen"), "Abbrechen", holen: true); sleep(2); soll("keine", "Abbrechen verwirft")
    tippe(el("Aendern"), "Aendern", holen: true); sleep(2); tippe(el("Feld H"), "Feld H", holen: true, unten: 0.5); bereit(); taste("Soja"); tastaturZu(); bild("helfer-aendern")
    tippe(el("Speichern H"), "Speichern H", holen: true); sleep(13); soll("Soja", "geändert"); bild("helfer-geaendert")
    auf("seite.html?gast&zu&helfer=1&h2&abriss=3"); punkt(4); sleep(1); tippe(el("Feld H"), "Feld H", holen: true, unten: 0.5); bereit(); taste("Milch\n"); sleep(1); bild("helfer-ab-1"); warteAuf("Nochmal", 30); sleep(2); lage("Hinweis Kasten"); lage("Nochmal"); bild("helfer-hinweis")
    tippe(el("Nochmal"), "Nochmal"); sleep(8); soll("Milch", "zweiter Versuch"); bild("helfer-nochmal")
    // Herz unterm Dach (PR 101) auch bei den Gästen, der Endstand bleibt mit &halt stehen
    auf("seite.html?gast&zu&halt&h3"); punkt(4); tippe(el("Nein A"), "Nein A", holen: true); sleep(2); tippe(el("Senden"), "Senden", holen: true); warteAuf("Fertig", 15); sleep(1); bild("herz-gast")
  }
  // Kartenlinks und Unterkünfte öffnen das richtige Ziel in einem neuen Tab (PR 96, 98), Grafik mit gleich langen Texten (PR 99). Echte Adressen und Wortlaut prüft der allgemeine Test.
  func links() {
    auf("seite.html?gast&zu&l0"); punkt(1); sleep(2); bild("grafik-beschriftung")
    for n in 1...8 {
      auf("seite.html?gast&zu&l\(n)&zeig=\(n)"); sleep(1); bild("link-\(n)"); let e = el("Link \(n)")
      if !tippe(e, "Link \(n)", holen: true) { continue }; sleep(4); sag("\(el("Ziel \(n)").exists ? "OK" : "FALSCH") Link \(n) öffnet Ziel \(n)"); if n == 1 { bild("ziel") }
    }
  }
  // Menüleiste (Lücke darüber, Überdeckung darunter) und Flimmern: Bildschirmaufnahme, Auswertung auf dem Rechner (werkzeug/leiste_mass.py, flimmer.py)
  func rollen(_ v: Double, _ runter: Bool, _ mal: Int, halten: Double = 0) {
    for _ in 0..<mal { p(0.03, runter ? 0.78 : 0.30).press(forDuration: 0.03, thenDragTo: p(0.03, runter ? 0.30 : 0.78), withVelocity: XCUIGestureVelocity(rawValue: CGFloat(v)), thenHoldForDuration: halten) }
  }
  func tempo() {
    for (n, v, mal) in [("langsam", 130.0, 4), ("normal", 600.0, 6), ("schnell", 2500.0, 8)] {
      sag("ROLLEN \(n) runter"); rollen(v, true, mal, halten: n == "langsam" ? 0.2 : 0); sleep(1); sag("ROLLEN \(n) hoch"); rollen(v, false, mal); sleep(1)
    }
    sag("ROLLEN wisch"); for _ in 0..<5 { s.swipeUp(velocity: 8000) }; sleep(1); for _ in 0..<5 { s.swipeDown(velocity: 8000) }; sleep(1)
  }
  func leiste() {
    for art in ["streifen", "echt"] {
      let n = "\(modus)-\(art)"
      auf("seite.html?gast&zu&v1\(art == "streifen" ? "&streifen" : "")&film=\(n)", 6); tempo()
      for i in 1...7 { sag("ABSCHNITT \(i)"); punkt(i); rollen(130, true, 1); rollen(130, false, 1) }
      // Tastatur auf und zu, danach langsam weiter
      if art == "echt" { punkt(4); tippe(el("Nein A"), "Nein A", holen: true); tippe(el("Feld Text"), "Feld Text", holen: true, unten: 0.5); bereit(); taste("Test"); zieh(0.03, 0.45, 0.03, 0.20); bild("leiste-tastatur"); zieh(0.03, 0.20, 0.03, 0.45); tastaturZu(); sag("NACH TASTATUR"); rollen(130, true, 2); rollen(130, false, 2); rollen(600, true, 2) }
      bild("leiste-\(art)"); auf("seite.html?leer&filmende", 3)
    }
  }
  // Ortsfotos: Abstand und Ecken ansehen, Antippen vergrößert, schließt wieder (PR 106, 107). Anrede einmal eingeblendet (PR 108): ANREDE 1 in messung.txt
  func wegweiser() {
    for i in 1...2 {
      auf("seite.html?gast&zu&ziel=ort-\(i)&w\(i)", 4); bild("wegweiser-\(i)"); tippe(el("Ort \(i)"), "Ort \(i)"); sleep(2)
      sag("\(el("Foto zu").exists ? "OK" : "FALSCH") Ort \(i) groß"); bild("wegweiser-\(i)-gross")
      if i == 1 { tippe(el("Foto zu"), "Foto zu") } else { p(0.5, 0.12).tap() }
      sleep(2); sag("\(el("Foto zu").exists ? "FALSCH" : "OK") Ort \(i) wieder zu"); bild("wegweiser-\(i)-zu")
    }
    // ein Wischer über das Foto scrollt und öffnet nichts
    auf("seite.html?gast&zu&ziel=ort-1&w3", 4); zieh(0.5, 0.52, 0.5, 0.32); sleep(1); sag("\(el("Foto zu").exists ? "FALSCH" : "OK") Wischen öffnet kein Foto")
    // VIP-Foto bei langsamem Netz: Ring statt Kasten mit Bildtext, dann das Foto (PR 109), Bilder ansehen
    auf("seite.html?gast&zu&ziel=vip&langsam=1", 4); p(0.5, 0.5).tap(); bild("vip-laedt-1"); bild("vip-laedt-2"); sleep(6); bild("vip-da")
    auf("seite.html?gast&zu&anrede", 9); bild("anrede")
    // PR 115: Satz zwischen den Orten, Fragen passend zur Anrede. Zeilen TEXTE in messung.txt (werkzeug/ende.py), Bilder ansehen
    auf("seite.html?gast&zu&ziel=satz&x1", 9); bild("orte-satz"); punkt(7); sleep(1); bild("fragen-familie")
    auf("seite.html?gast&zu&solo=1&x2", 9); punkt(7); sleep(1); bild("fragen-einzelgast")
  }
  // Seitenende (PR 105): Leiste bleibt beim Wischen bis ganz unten stehen, Herunterziehen lädt am Anfang neu, sonst nicht. Auswertung: werkzeug/ende.py
  func zug(_ y1: Double, _ y2: Double, _ v: Double, halten: Double = 0.4) { p(0.03, y1).press(forDuration: 0.05, thenDragTo: p(0.03, y2), withVelocity: XCUIGestureVelocity(rawValue: CGFloat(v)), thenHoldForDuration: halten) }
  func herunter(_ n: String) { sag("ZIEHEN \(n)"); zug(0.25, 0.88, 500, halten: 1.0); sleep(6); sag("ZIEHEN ENDE \(n)") }
  func seitenende() {
    auf("seite.html?gast&zu&e1&film=\(modus)-ende", 6)
    for k in 1...3 { sag("UNTEN schnell \(k)"); for _ in 1...5 { s.swipeUp(velocity: 8000) }; sleep(2); if k < 3 { zug(0.35, 0.75, 1500) } }
    sag("UNTEN ziehen"); zug(0.80, 0.30, 300, halten: 0.8); zug(0.80, 0.30, 1500, halten: 0.8); sleep(1); bild("unten-gezogen"); sag("UNTEN langsam hoch"); zug(0.40, 0.75, 120); auf("seite.html?leer&filmende", 3)
    auf("seite.html?gast&zu&e2", 6); herunter("frisch"); for _ in 1...6 { s.swipeUp(velocity: 8000) }; sleep(1); herunter("am Seitenende"); punkt(3); sleep(1); herunter("Mitte")
    for _ in 1...9 { s.swipeDown(velocity: 8000) }; sleep(2); herunter("nach Ausflug"); bild("oben-neu-geladen")
  }
  func neuLaden(_ w: UInt32 = 5) -> Bool {
    let b = s.buttons["ReloadButton"].firstMatch, c = s.buttons["Reload"].firstMatch
    if b.exists { b.tap() } else if c.exists { c.tap() } else { sag("KEIN NEULADEN-KNOPF"); return false }
    sleep(w); return true
  }
  // Je Abschnitt dreimal neu laden: Einladung bleibt offen, Stelle bleibt gleich (PR 94, 97). werkzeug/zoom.py vergleicht die Lage aus messung.txt.
  func neuladen() {
    for (i, n) in ["", "geschichte", "ablauf", "orte", "anmeldung", "geschenke", "kontakt", "fragen"].enumerated() where i > 0 {
      auf("seite.html?gast&zu&n\(i)"); punkt(i); sleep(2); sag("NEULADEN \(n) 0"); bild("neuladen-\(n)-vorher")
      for k in 1...3 { if !neuLaden() { return }; sag("NEULADEN \(n) \(k)") }
      bild("neuladen-\(n)-nachher"); sag("\(el("Punkt \(i)").exists ? "OK" : "FALSCH") nach Neuladen offen: \(n)")
    }
    // direkt nach dem Neuladen selbst scrollen: darf nicht zurückspringen
    auf("seite.html?gast&zu&n9"); punkt(3); sleep(1); if neuLaden(1) { zieh(0.03, 0.35, 0.03, 0.75); zieh(0.03, 0.35, 0.03, 0.75); sag("SCROLLEN 0"); bild("neuladen-scrollen-1"); sleep(4); sag("SCROLLEN 1"); bild("neuladen-scrollen-2") }
    // über die Passwortseite, ohne „Merken“ und mit: Fläche über der Leiste nach der Tastatur (PR 100), #geschichte ist kein Gäste-Link (PR 94)
    for merken in [false, true] {
      let v = merken ? "gemerkt" : "ohne"
      auf("seite.html?leer"); auf("login/?n\(v)"); let f = s.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == 'Testfeld' OR placeholderValue == 'Testfeld'")).firstMatch
      if !tastaturDa() { tippe(f, "Testfeld"); bereit() }; taste("test"); if merken { tippe(anf("Merken"), "Merken"); sleep(1); if !tastaturDa() { tippe(f, "Testfeld") } }
      taste("\n"); sleep(8); weg(); bild("deckel-\(v)-offen"); zieh(0.03, 0.75, 0.03, 0.35); sleep(1); bild("deckel-\(v)-gescrollt"); s.swipeUp(velocity: 6000); bild("deckel-\(v)-wisch"); sleep(2); bild("deckel-\(v)-ruhe")
      if merken { punkt(1); bild("neuladen-login-vorher"); for k in 1...2 { if neuLaden(6) { sag("\(el("Punkt 1").exists ? "OK" : "FALSCH") Passwortseite nach Neuladen \(k)"); bild("neuladen-login-\(k)") } } }
    }
  }
  // Grafik „Wie alles begann“ groß (PR 95): öffnen, kein Zoom, quer, schließen, danach ein normales Foto
  func grafik() {
    auf("seite.html?gast&zu&gr"); punkt(1); sleep(1); let e = el("Grafik"); if !tippe(e, "Grafik", holen: true, unten: 0.7) { return }; sleep(2); bild("grafik-gross")
    sag("\(el("Foto zu").exists ? "OK" : "FALSCH") Grafik offen"); sag("ZOOM grafik"); s.webViews.firstMatch.pinch(withScale: 2.5, velocity: 3); sleep(2); sag("ZOOMENDE grafik"); bild("grafik-nach-zoom")
    XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); bild("grafik-quer"); XCUIDevice.shared.orientation = .portrait; sleep(3)
    tippe(el("Foto zu"), "Foto zu"); sleep(1); bild("grafik-zu"); tippe(el("Karte rechts"), "Karte rechts"); sleep(2); p(0.5, 0.42).tap(); sleep(2); bild("grafik-danach-foto"); if el("Foto zu").exists { tippe(el("Foto zu"), "Foto zu") }
  }
  // Zoom-Sperre auf Fotos. Vergrößerung steht als vs in messung.txt, werkzeug/zoom.py ordnet sie zu. Text ist die Kontrolle.
  func kneif(_ e: XCUIElement, _ n: String) {
    if !e.waitForExistence(timeout: 4) { sag("FEHLT " + n); return }
    sag("ZOOM \(n)"); s.webViews.firstMatch.pinch(withScale: 2.5, velocity: 3); sleep(2); bild("zoom-\(n)"); sag("ZOOMENDE \(n)")
    s.webViews.firstMatch.pinch(withScale: 0.3, velocity: -3.0); sleep(1); sag("ZURUECK \(n)")
  }
  func doppel(_ e: XCUIElement, _ n: String) { sag("ZOOM doppelt \(n)"); e.doubleTap(); sleep(2); bild("doppelt-\(n)"); sag("ZOOMENDE doppelt \(n)") }
  func zoom() {
    // Kontrolle zuerst, danach jedes Foto auf einer frisch geladenen Seite
    auf("seite.html?gast&zu&z0"); punkt(4); kneif(el("Senden"), "kontrolle-text")
    auf("seite.html?gast&zu&z1"); punkt(1); tippe(el("Zahl 3"), "Zahl 3", holen: true); sleep(3); kneif(el("Bild 3"), "fotoreihe")
    zieh(0.5, 0.45, 0.51, 0.25); bild("zoom-fotoreihe-scrollen")
    for (i, n) in ["ort-1", "ort-2", "vip", "kontakt"].enumerated() {
      auf("seite.html?gast&zu&ziel=\(n)&z\(i + 2)", 4); sag("ZOOM \(n)"); p(0.5, 0.5).tap(); sleep(1); if el("Foto zu").exists { tippe(el("Foto zu"), "Foto zu"); sleep(1) }
      s.webViews.firstMatch.pinch(withScale: 2.5, velocity: 3); sleep(2); bild("zoom-\(n)"); sag("ZOOMENDE \(n)")
      auf("seite.html?gast&zu&ziel=\(n)&y\(i + 2)", 4); if n != "vip" { doppel(s.webViews.firstMatch, n) }
      auf("seite.html?gast&zu&ziel=\(n)&x\(i + 2)", 4); zieh(0.5, 0.52, 0.5, 0.32); bild("zoom-\(n)-scrollen")
    }
    // Schon gezoomt: auf dem Foto muss man wieder herauskommen
    auf("seite.html?gast&zu&z8"); punkt(4); s.webViews.firstMatch.pinch(withScale: 2.0, velocity: 3); sleep(1); auf("seite.html?gast&zu&ziel=ort-1&z8b", 4); s.webViews.firstMatch.pinch(withScale: 2.0, velocity: 3); sleep(1); bild("zoom-heraus-vorher"); s.webViews.firstMatch.pinch(withScale: 0.3, velocity: -3.0); sleep(2); bild("zoom-heraus-nachher")
    auf("seite.html?gast&zu&z9"); punkt(1); tippe(el("Zahl 3"), "Zahl 3", holen: true); sleep(3); p(0.5, 0.42).tap(); sleep(2)
    sag("ZOOM gross"); s.webViews.firstMatch.pinch(withScale: 2.5, velocity: 3); sleep(2); bild("zoom-gross"); sag("ZOOMENDE gross")
    if el("Foto zu").exists { tippe(el("Foto zu"), "Foto zu"); sleep(1); bild("zoom-gross-zu") } else { sag("Foto nach Geste schon zu") }
  }
  func menue() {
    auf("seite.html?gast&zu&m")
    for i in 1...7 {
      let e = el("Punkt \(i)"); if e.waitForExistence(timeout: 3), e.frame.midX > s.frame.width - 50 { tippe(el("Menue rechts"), "Menue rechts"); sleep(1) }
      tippe(e, "Punkt \(i)"); sleep(2); if i % 2 == 0 || i == 7 { bild("menue-\(i)") }
    }
    for i in 1...3 { let z = s.buttons["BackButton"].firstMatch, z2 = s.buttons["Back"].firstMatch; if z.exists { z.tap() } else if z2.exists { z2.tap() } else { sag("KEIN ZURUECK") }; sleep(2); if i != 2 { bild("zurueck-\(i)") } }
    zieh(0.03, 0.6, 0.03, 0.5); bild("nach-zurueck-gescrollt")
    zieh(0.8, 0.105, 0.2, 0.105); bild("leiste-gewischt"); tippe(el("Menue links"), "Menue links"); sleep(1); bild("leiste-links")
    for (n, l) in [("ablauf", "Punkt 2"), ("form", "Punkt 4")] {
      let e = el(l); if e.exists, e.frame.midX > s.frame.width - 50 { tippe(el("Menue rechts"), "Menue rechts"); sleep(1) }
      if e.exists, e.frame.midX < 50 { tippe(el("Menue links"), "Menue links"); sleep(1) }
      tippe(e, l); sleep(2); zieh(0.03, 0.7, 0.03, 0.4); bild("drehen-\(n)-vorher")
      XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); bild("drehen-\(n)-quer")
      XCUIDevice.shared.orientation = .portrait; sleep(3); bild("drehen-\(n)-nachher")
    }
    for _ in 0..<9 { s.swipeUp(velocity: .fast) }; sleep(2); bild("ende")
  }
  // Aktiver Menüpunkt mittig (PR 110): die Seite schreibt unten „Lage <Nr> <Abweichung> <Überschrift zur Leiste> <falsche Abstände>“. Nr 0 = keiner markiert
  func mittig(_ wo: String, _ nr: Int? = nil, sprung: Bool = false) {
    let e = anf("Lage "); guard e.waitForExistence(timeout: 4), let b = try? e.snapshot() else { sag("FALSCH mittig \(wo): keine Lage lesbar"); return }
    let w = b.label.split(separator: " ").compactMap { Int($0) }
    let gut = w.count == 4 && abs(w[1]) <= 2 && w[3] == 0 && (nr == nil || nr == w[0]) && (!sprung || (w[2] >= 8 && w[2] <= 28)); // w[2] Überschrift zur Leiste, w[3] falsche Abstände (PR 113)
    sag("\(gut ? "OK" : "FALSCH") mittig \(wo): \(b.label)")
  }
  func mitte() {
    auf("seite.html?gast&zu&mitte"); mittig("Anfang")
    for i in [1, 4, 7, 2, 6, 3, 5] { punkt(i); sleep(2); mittig("Tipp auf \(i)", i, sprung: true); bild("mitte-tipp-\(i)") }
    XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); mittig("quer"); bild("mitte-quer")
    XCUIDevice.shared.orientation = .portrait; sleep(3); mittig("wieder hoch"); bild("mitte-hoch")
    auf("seite.html?gast&zu&mitte&w")
    for i in 1...24 { zieh(0.03, 0.75, 0.03, 0.3); sleep(2); mittig("gewischt \(i)"); if i % 4 == 0 { bild("mitte-wisch-\(i)") } }
    for _ in 0..<12 { s.swipeDown(velocity: .fast) }; sleep(3); mittig("wieder ganz oben"); bild("mitte-oben")
  }
  // Sprungziele mit eingeklappter Adresszeile und Streifen hinter der Uhrzeit bei schnellem Wischen
  func streifen() {
    auf("seite.html?gast&zu&s", 1); bild("gruss-wiederkommen"); sleep(4)
    for k in 1...4 { s.swipeUp(velocity: 6000); for b in 1...3 { bild("wisch-ab\(k)-\(b)") } }
    sleep(2); bild("eingeklappt")
    for i in [2, 4, 6, 1] { zieh(0.03, 0.75, 0.03, 0.35); punkt(i); bild("sprung-eingeklappt-\(i)") }
    for _ in 0..<3 { s.swipeUp(velocity: 6000) }
    for k in 1...3 { s.swipeDown(velocity: 6000); for b in 1...3 { bild("wisch-auf\(k)-\(b)") } }
    auf("seite.html?gast&zu&s&rot"); bild("rot-oben")
    for k in 1...5 { s.swipeUp(velocity: 6000); bild("rot-ab\(k)-1"); sleep(2); bild("rot-ab\(k)-2") }
    for k in 1...3 { s.swipeDown(velocity: 6000); bild("rot-auf\(k)-1"); sleep(2); bild("rot-auf\(k)-2") }
  }
  func geschichte() {
    auf("seite.html?gast&zu&g"); tippe(el("Punkt 1"), "Punkt 1"); sleep(2)
    tippe(el("Zahl 10"), "Zahl 10", holen: true); sleep(3); bild("zahl10")
    tippe(el("Punkt 1"), "Punkt 1"); sleep(2); tippe(el("Zahl 3"), "Zahl 3", holen: true); sleep(3); bild("zahl3")
    zieh(0.75, 0.45, 0.25, 0.46); sleep(1); bild("karte-gewischt")
    for k in 1...3 { p(0.88, 0.6).press(forDuration: 0.02, thenDragTo: p(0.08, 0.6), withVelocity: XCUIGestureVelocity(rawValue: 5000), thenHoldForDuration: 0.0); sleep(2); bild("karte-kraeftig-\(k)") }
    p(0.12, 0.6).press(forDuration: 0.02, thenDragTo: p(0.92, 0.6), withVelocity: XCUIGestureVelocity(rawValue: 5000), thenHoldForDuration: 0.0); sleep(2); bild("karte-kraeftig-zurueck")
    tippe(el("Karte rechts"), "Karte rechts"); sleep(2); tippe(el("Karte links"), "Karte links"); sleep(2); tippe(el("Karte rechts"), "Karte rechts"); sleep(2); bild("karte-pfeil")
    tippe(el("Station 9"), "Station 9"); sleep(2); bild("karte-punkt")
    p(0.5, 0.42).tap(); sleep(2); bild("foto-gross"); zieh(0.5, 0.6, 0.5, 0.3); zieh(0.5, 0.3, 0.5, 0.6); sag("nach Ziehen im Foto"); bild("foto-gezogen")
    XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); bild("foto-quer"); XCUIDevice.shared.orientation = .portrait; sleep(3); bild("foto-wieder-hoch")
    tippe(el("Foto zu"), "Foto zu"); sleep(1); bild("foto-zu"); zieh(0.03, 0.6, 0.03, 0.4); bild("nach-foto-gescrollt")
    tippe(el("Punkt 1"), "Punkt 1"); sleep(2); tippe(el("Zahl 3"), "Zahl 3", holen: true); sleep(3); p(0.5, 0.42).tap(); sleep(2)
    s.webViews.firstMatch.pinch(withScale: 2, velocity: 2); sleep(1); bild("foto-gezoomt"); p(0.5, 0.5).tap(); sag("TIPP aufs gezoomte Foto"); sleep(2); bild("foto-zu-nach-zoom")
    auf("seite.html?gast&zu&g2"); tippe(el("Punkt 1"), "Punkt 1"); sleep(2); tippe(el("Zahl 3"), "Zahl 3", holen: true); sleep(3)
    zieh(0.5, 0.45, 0.51, 0.25); bild("senkrecht-ab-karte")
  }
  func umschlag() {
    auf("seite.html?gast&u"); bild("willkommen"); zieh(0.03, 0.8, 0.03, 0.4)
    tippe(el("Weiter"), "Weiter"); sleep(2); bild("willkommen-zu"); zieh(0.5, 0.7, 0.5, 0.4); bild("danach-scrollen")
    tippe(s.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'E '")).firstMatch, "Umschlag"); sleep(2); bild("umschlag-auf")
    tippe(el("Zu"), "Zu"); sleep(2); zieh(0.5, 0.7, 0.5, 0.4); bild("umschlag-zu")
  }
  func zugang() {
    auf("seite.html?leer"); auf("login/?a"); bild("pw-start"); sag("Tastatur gleich offen: \(tastaturDa())")
    let f = s.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == 'Testfeld' OR placeholderValue == 'Testfeld'")).firstMatch
    func feld() { if !tastaturDa() { tippe(f, "Testfeld"); bereit() } }
    feld(); taste("ab"); bild("pw-getippt")
    tippe(el("Zeigen"), "Zeigen"); sleep(1); sag("Tastatur nach Zeigen: \(tastaturDa())"); feld(); bild("pw-sichtbar"); taste("c\n"); sleep(3); bild("pw-falsch")
    auf("seite.html?leer"); auf("login/?einmal"); feld(); taste("test"); bild("pw-vor")
    tippe(anf("Merken"), "Merken"); sleep(1); feld(); taste("\n"); sleep(8); weg(); bild("pw-offen")
    punkt(4); tippe(el("Ja A"), "Ja A", holen: true); sleep(2); bild("pw-ja")
    auf("login/?wieder"); bild("pw-gemerkt")
    auf("seite.html?leer"); XCUIDevice.shared.orientation = .landscapeLeft; sleep(3)
    auf("login/?quer"); bild("quer-start"); feld(); bild("quer-tastatur"); taste("test"); bild("quer-getippt"); taste("\n"); sleep(8); weg(); bild("quer-offen")
    XCUIDevice.shared.orientation = .portrait; sleep(3); bild("quer-zurueck-hochkant")
  }
  func test0Adaptiv() throws {
    m = modus + "-a"; if modus != "adaptiv" { return }
    nummerNull = true; try start(); T.adaptivAn = adaptiv(); bild("adaptiv-an"); XCTAssertTrue(T.adaptivAn, "adaptiv nicht an")
  }
  func test1Form() throws { m = modus + "-f"; try start(); formular() }
  func test1Senden() throws { m = modus + "-r"; try start(); senden() }
  func test1Helfer() throws { m = modus + "-h"; try start(); helfer() }
  func test1Links() throws { m = modus + "-l"; try start(); links() }
  func test9Leiste() throws { m = modus + "-v"; try start(); leiste() }
  func test1Wegweiser() throws { m = modus + "-w"; try start(); wegweiser() }
  func test8Seitenende() throws { m = modus + "-e"; try start(); seitenende() }
  func test1Kasten() throws { m = modus + "-k"; try start(); kasten() }
  func test1Personen() throws { m = modus + "-p"; try start(); personen() }
  func test8Neuladen() throws { m = modus + "-n"; try start(); neuladen() }
  func test7Zoom() throws { m = modus + "-q"; try start(); zoom(); grafik() }
  func test2Menue() throws { m = modus + "-m"; try start(); menue() }
  func test2Mitte() throws { m = modus + "-t"; try start(); mitte() }
  func test3Geschichte() throws { m = modus + "-g"; try start(); geschichte() }
  func test4Umschlag() throws { m = modus + "-u"; try start(); umschlag() }
  func test5Zugang() throws { m = modus + "-z"; try start(); zugang() }
  func test6Streifen() throws { m = modus + "-s"; try start(); streifen() }
}
