#!/usr/bin/env bash
set -u
cd "$(dirname "$0")"; mkdir -p /tmp/aus; export AUS=/tmp/aus ABLEGEN="bash $PWD/ablegen.sh"
I=/tmp/aus/info.txt; sag() { echo "$(date -u +%H:%M:%S) $*" | tee -a $I; }
command -v convert >/dev/null || { sudo apt-get update -qq; sudo apt-get install -y -qq imagemagick; } > /tmp/aus/apt.txt 2>&1
command -v convert >/dev/null || { sag "convert fehlt"; exit 1; }
python3 -m pip install --break-system-packages -q opencv-python-headless numpy > /tmp/aus/pip.txt 2>&1; python3 -c 'import cv2' 2>> $I || sag "OpenCV fehlt, Flimmern nicht auswertbar"
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
sudo udevadm control --reload-rules; sudo udevadm trigger --name-match=kvm; ls -l /dev/kvm >> $I
export ANDROID_AVD_HOME=$HOME/.android/avd; mkdir -p "$ANDROID_AVD_HOME"; S=$ANDROID_HOME; export PATH="$(ls -d $S/cmdline-tools/*/bin | tail -1):$S/platform-tools:$S/emulator:$PATH"
yes 2>/dev/null | sdkmanager --licenses >/dev/null 2>&1
sdkmanager --install emulator platform-tools > /tmp/sdk.log 2>&1; tail -c 300 /tmp/sdk.log | tr '\r' '\n' | tail -2 >> $I; sag "Emulator: $(emulator -version 2>&1 | grep -i version | head -1)"
sdkmanager --list 2>/dev/null | grep -oE 'system-images;android-[0-9.]+;google_apis(_playstore)?(_ps16k)?;x86_64' | sort -u > /tmp/alle.txt; tail -20 /tmp/alle.txt >> $I
# Android-Version und Grafik kommen aus dem Auftrag (VERSION, GPU); Ausgabe mit Play Store enthält Chrome
grep -E "android-$VERSION;google_apis_playstore(_ps16k)?;" /tmp/alle.txt | awk '{print length($0), $0}' | sort -n | head -1 | cut -d' ' -f2 > /tmp/wahl.txt
sag "Auftrag: $(cat /tmp/wahl.txt), Grafik $GPU"; $ABLEGEN
cat /tmp/wahl.txt /tmp/wahl.txt > /tmp/w2 && mv /tmp/w2 /tmp/wahl.txt # bei Startfehler ein zweiter Versuch
OK=
while read -r B <&3; do
  grep -rhoiE "^(GLDMA2?|ReadColorBufferDma|.*ColorBufferDma.*|GLDirectMem|Vulkan) *=.*" $S/emulator/lib/advancedFeatures.ini >> $I; sag "lade $B"; yes 2>/dev/null | sdkmanager --install "$B" > /tmp/sdk.log 2>&1; [ -d "$S/${B//;//}" ] || { sag "Download fehlgeschlagen: $(tr '\r' '\n' < /tmp/sdk.log | tail -2)"; continue; }
  echo no | avdmanager create avd -f -n t -k "$B" -d pixel_7 > /tmp/avd.log 2>&1 || { tail -3 /tmp/avd.log >> $I; sag "Gerät anlegen fehlgeschlagen"; continue; }
  A=$ANDROID_AVD_HOME/t.avd/config.ini; [ -f "$A" ] || { sag "Gerät nicht am erwarteten Ort: $(find ~ -name 't.ini' 2>/dev/null)"; exit 1; }
  sed -i -E '/^(hw.keyboard|hw.ramSize|disk.dataPartition.size) *=/d' "$A"; { echo hw.keyboard=no; echo hw.ramSize=4096; echo disk.dataPartition.size=6G; } >> "$A" 
  emulator -avd t -no-window -gpu $GPU $MEHR -noaudio -no-boot-anim -no-snapshot -cores 4 -camera-back none -camera-front none > /tmp/emu.log 2>&1 & E=$!
  for i in $(seq 1 90); do kill -0 $E 2>/dev/null || break; [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && OK=1 && break; sleep 4; done
  if [ -n "$OK" ]; then
    adb shell cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.threebutton; sag "Android läuft, warte auf Chrome ($(convert -version | head -1 | cut -c1-40))"; $ABLEGEN; BEREIT=
    for i in $(seq 1 80); do
      adb shell am get-started-user-state 0 2>/dev/null | grep -q RUNNING_UNLOCKED && adb shell 'ls /sdcard/Download' >/dev/null 2>&1 && adb shell cmd package resolve-activity --brief -a android.intent.action.VIEW -d http://localhost:8123/ -p com.android.chrome 2>/dev/null | grep -q '^com.android.chrome/' && BEREIT=1 && break; sleep 4; done
    if [ -n "$BEREIT" ]; then
      (adb logcat -v time > /tmp/logcat.txt 2>&1 &)
      while read -r K <&4; do adb shell "$K" >/dev/null 2>&1; sleep 1; done 4< befehle.txt
      # erst weiter, wenn Android 40 s am Stück ruhig läuft; bei Dauer-Neustarts aufgeben
      R=0; P=; W=0; for i in $(seq 1 50); do N=$(adb shell pidof system_server | tr -d '\r'); if [ -n "$N" ] && [ "$N" = "$P" ] && adb shell am get-started-user-state 0 2>/dev/null | grep -q RUNNING_UNLOCKED; then R=$((R+1)); else R=0; [ "$N" = "$P" ] || W=$((W+1)); fi; P=$N; [ $R -ge 8 ] && break; [ $W -ge 7 ] && break; sleep 5; done; sag "ruhig: $R, Neustarts: $((W-1))"; $ABLEGEN
      [ $R -ge 8 ] || BEREIT=
    fi
    if [ -n "$BEREIT" ]; then
      sag "Chrome bereit: $B"; timeout 1500 node pruefen.mjs > /tmp/aus/konsole.txt 2>&1; sag "Prüfung beendet mit $?"; [ -s /tmp/aus/ergebnis.json ] && exit 0; else sag "Chrome nicht bereit: $B"; fi
    # Fehlersuche
    { adb logcat -d -b crash | cut -c1-260 | head -90; grep -E 'Abort message|Fatal signal' /tmp/logcat.txt | cut -c1-260 | sort | uniq -c | tail -20; grep -A14 'FATAL EXCEPTION IN SYSTEM' /tmp/logcat.txt | cut -c1-220 | head -40; adb shell pm path com.android.chrome; adb shell pm list packages | grep -iE 'chrome|browser|webview|trichrome'; adb shell dumpsys package com.android.chrome | grep -E 'versionName|enabled=|installed=|pkgFlags' | head; adb shell am get-started-user-state 0; adb shell dumpsys window | grep mCurrentFocus; adb shell 'cat /proc/net/unix | grep -i devtools'; adb logcat -d -t 4000 | grep -iE 'chrome|FATAL|ANR' | tail -40; } > "/tmp/aus/fehlersuche-$(echo $B | tr ';' _).txt" 2>&1
    adb exec-out screencap -p > /tmp/b.png && convert /tmp/b.png -resize 50% "/tmp/aus/fehlersuche-$(echo $B | tr ';' _).jpg"; $ABLEGEN; OK=
  else sag "$B startet nicht"; tail -5 /tmp/emu.log >> $I; fi
  adb emu kill >/dev/null 2>&1; sleep 5; kill $E 2>/dev/null; wait $E 2>/dev/null; adb kill-server; sleep 2
done 3< /tmp/wahl.txt
sag "Prüfung kam auf keinem Android zustande"; exit 1
