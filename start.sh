#!/bin/sh
# Startet den Spielserver von Hand und nach einem Update wieder neu. Beenden mit Strg+C.
cd "$(dirname "$0")" || exit 1
trap 'exit 0' INT TERM
while true; do
  node server.js
  sleep 2
done
