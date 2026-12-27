#!/usr/bin/env bash
set -u
cd "$(dirname "$0")"; mkdir -p /tmp/aus; export AUS=/tmp/aus ABLEGEN="bash $PWD/ablegen.sh"
I=/tmp/aus/info.txt; sag() { echo "$(date -u +%H:%M:%S) $*" | tee -a $I; }
which convert >/dev/null || sudo apt-get install -y -qq imagemagick >/dev/null
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
sudo udevadm control --reload-rules; sudo udevadm trigger --name-match=kvm; ls -l /dev/kvm >> $I
export ANDROID_AVD_HOME=$HOME/.android/avd; mkdir -p "$ANDROID_AVD_HOME"; S=$ANDROID_HOME; export PATH="$(ls -d $S/cmdline-tools/*/bin | tail -1):$S/platform-tools:$S/emulator:$PATH"
yes 2>/dev/null | sdkmanager --licenses >/dev/null 2>&1
sdkmanager --install emulator platform-tools > /tmp/sdk.log 2>&1; tail -c 300 /tmp/sdk.log | tr '\r' '\n' | tail -2 >> $I; sag "Emulator: $(emulator -version 2>&1 | grep -i version | head -1)"
sdkmanager --list 2>/dev/null | grep -oE 'system-images;android-[0-9.]+;google_apis(_playstore)?(_ps16k)?;x86_64' | sort -u > /tmp/alle.txt; tail -20 /tmp/alle.txt >> $I
# neueste zuerst; je Version zuerst die normale Google-Ausgabe
sed -E 's/.*android-([0-9.]+);(.*);x86_64/\1 \2 &/' /tmp/alle.txt | awk '{split($1,v,"."); p=($2=="google_apis")?3:($2=="google_apis_playstore")?2:1; printf "%03d%03d %d %s\n", v[1], v[2], p, $3}' | sort -k1,1r -k2,2nr | awk '{print $3}' | head -5 > /tmp/wahl.txt
sag "Reihenfolge: $(tr '\n' ' ' < /tmp/wahl.txt)"; $ABLEGEN
OK=
while read -r B <&3; do
  sag "lade $B"; yes 2>/dev/null | sdkmanager --install "$B" > /tmp/sdk.log 2>&1; [ -d "$S/${B//;//}" ] || { sag "Download fehlgeschlagen: $(tr '\r' '\n' < /tmp/sdk.log | tail -2)"; continue; }
  echo no | avdmanager create avd -f -n t -k "$B" -d pixel_7 > /tmp/avd.log 2>&1 || { tail -3 /tmp/avd.log >> $I; sag "Gerät anlegen fehlgeschlagen"; continue; }
  A=$ANDROID_AVD_HOME/t.avd/config.ini; [ -f "$A" ] || { sag "Gerät nicht am erwarteten Ort: $(find ~ -name 't.ini' 2>/dev/null)"; exit 1; }
  sed -i -E '/^(hw.keyboard|hw.ramSize|disk.dataPartition.size) *=/d' "$A"; { echo hw.keyboard=no; echo hw.ramSize=4096; echo disk.dataPartition.size=6G; } >> "$A" 
  emulator -avd t -no-window -gpu swiftshader_indirect -noaudio -no-boot-anim -no-snapshot -cores 4 -camera-back none -camera-front none > /tmp/emu.log 2>&1 & E=$!
  for i in $(seq 1 90); do kill -0 $E 2>/dev/null || break; [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && OK=1 && break; sleep 4; done
  if [ -n "$OK" ]; then sleep 20; sag "Android läuft"; $ABLEGEN; if adb shell pm path com.android.chrome | grep -q package; then sag "gestartet mit $B"; break; fi; sag "$B hat kein Chrome"; OK=; else sag "$B startet nicht"; tail -5 /tmp/emu.log >> $I; fi
  adb emu kill >/dev/null 2>&1; sleep 5; kill $E 2>/dev/null
done 3< /tmp/wahl.txt
[ -n "$OK" ] || { sag "kein Android gestartet"; exit 1; }
$ABLEGEN
timeout 3000 node pruefen.mjs > /tmp/aus/konsole.txt 2>&1; sag "Prüfung beendet mit $?"
