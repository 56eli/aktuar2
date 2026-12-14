#!/bin/sh
# Seitenweise Textextrakte des DAV-Berichts (eine Datei je Seite, für prüfbare Seitenzahlen).
# Aufruf aus der Repo-Wurzel: sh gegenpruefung/docker/extract.sh <paper.pdf> [zielverzeichnis]
set -e
pdf="${1:?Aufruf: $0 <paper.pdf> [zielverzeichnis]}"
out="${2:-gegenpruefung/paper}"
n=$(pdfinfo "$pdf" | awk '/^Pages:/ {print $2}')
mkdir -p "$out"
i=1
while [ "$i" -le "$n" ]; do
  pdftotext -f "$i" -l "$i" -layout "$pdf" "$out/seite_$(printf %02d "$i").txt"
  i=$((i+1))
done
echo "pages=$n"
