#!/usr/bin/env bash
# Prova le regole di Firestore (firestore.rules) sull'emulatore locale.
# Serve: brew install openjdk@25 firebase-cli. Non tocca il progetto vero:
# il progetto "demo-planny" esiste solo nell'emulatore.
set -euo pipefail

cd "$(dirname "$0")/.."

# Java di Homebrew, senza cambiare il profilo della shell.
for prefix in /opt/homebrew/opt/openjdk@25 /usr/local/opt/openjdk@25; do
  if [ -d "$prefix" ]; then
    export JAVA_HOME="$prefix/libexec/openjdk.jdk/Contents/Home"
    export PATH="$prefix/bin:$PATH"
    break
  fi
done

firebase emulators:exec --only firestore --project demo-planny \
  "flutter test test/firestore_rules"
