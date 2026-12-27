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
  func auf(_ n: String, _ w: UInt32 = 5) { s.open(URL(string: "http://localhost:8133/\(n)")!); sleep(w); sag("AUF " + n) }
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
    for k in 1...3 { p(0.88, 0.45).press(forDuration: 0.02, thenDragTo: p(0.08, 0.45), withVelocity: XCUIGestureVelocity(rawValue: 5000), thenHoldForDuration: 0.0); sleep(2); bild("karte-kraeftig-\(k)") }
    p(0.12, 0.45).press(forDuration: 0.02, thenDragTo: p(0.92, 0.45), withVelocity: XCUIGestureVelocity(rawValue: 5000), thenHoldForDuration: 0.0); sleep(2); bild("karte-kraeftig-zurueck")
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
  func test2Menue() throws { m = modus + "-m"; try start(); menue() }
  func test3Geschichte() throws { m = modus + "-g"; try start(); geschichte() }
  func test4Umschlag() throws { m = modus + "-u"; try start(); umschlag() }
  func test5Zugang() throws { m = modus + "-z"; try start(); zugang() }
  func test6Streifen() throws { m = modus + "-s"; try start(); streifen() }
}
