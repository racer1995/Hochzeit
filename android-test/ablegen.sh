#!/usr/bin/env bash
# Legt den Zwischenstand im Branch ab (nur android-test/ergebnis)
cd "$(dirname "$0")/.."
git config user.name "github-actions[bot]"; git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
Z=android-test/ergebnis/${GITHUB_SHA:0:7}-$NAME; mkdir -p "$Z"; rsync -a --exclude='*.png' /tmp/aus/ "$Z"/
git add -A "$Z"; git diff --cached --quiet && exit 0
git commit -qm "Android-Test: Zwischenstand"
for i in 1 2 3 4 5 6 7 8; do git pull -q --rebase origin "$GITHUB_REF_NAME" && git push -q origin HEAD:"$GITHUB_REF_NAME" && break; sleep $((RANDOM % 6 + 2)); done
