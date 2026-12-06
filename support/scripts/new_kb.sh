#!/bin/sh
# Start a knowledge base and bring its source documents in as text.
#   new_kb.sh <YYYY-MM-DD> <slug> <document>...
# Makes ${KNOWBASE_IT_HOME:-~/knowbases}/<date>-<slug>/ with sources/, and topics/: a local git repository
# that stays on this computer. Each document is copied to sources/ as text: a PDF through `pdftotext -layout`,
# Markdown and plain text as they are, anything else through pandoc. sources/SOURCES.tsv keeps where each came
# from and its sha256. Exit 3, nothing made: the folder syncs to the cloud. Exit 2: a document could not be
# read (named); the ones that could be read are there.
set -eu
[ $# -ge 3 ] || { echo "usage: new_kb.sh <YYYY-MM-DD> <slug> <document>..." >&2; exit 1; }
day="$1"; slug="$2"; shift 2
home="${KNOWBASE_IT_HOME:-$HOME/knowbases}"
case "$home" in
  *"Mobile Documents"*|*CloudStorage*|*Dropbox*|*OneDrive*|*"Google Drive"*|*iCloud*)
    echo "REFUSED: $home syncs to the cloud. Source documents are often confidential: set KNOWBASE_IT_HOME to a folder that stays on this computer." >&2
    exit 3 ;;
esac
dir="$home/$day-$slug"
mkdir -p "$dir/sources" "$dir/topics"
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
failed=""
for doc in "$@"; do
  if [ ! -f "$doc" ]; then echo "NOT READ: $doc is not a file" >&2; failed="$failed $doc"; continue; fi
  base="$(basename "$doc")"; name="${base%.*}"; out="$dir/sources/$name.txt"
  case "$base" in
    *.pdf|*.PDF)
      if ! command -v pdftotext >/dev/null 2>&1 || ! pdftotext -layout "$doc" "$out"; then
        echo "NOT READ: $doc (pdftotext is missing or failed)" >&2; failed="$failed $doc"; continue
      fi ;;
    *.md|*.txt|*.markdown) cp "$doc" "$out" ;;
    *)
      if ! command -v pandoc >/dev/null 2>&1 || ! pandoc "$doc" -t plain --wrap=none -o "$out"; then
        echo "NOT READ: $doc (pandoc is missing or cannot read it)" >&2; failed="$failed $doc"; continue
      fi ;;
  esac
  if [ ! -s "$out" ]; then
    echo "NOT READ: $doc gave no text (a scanned PDF needs OCR first)" >&2
    [ -e "$out" ] && rm "$out"
    failed="$failed $doc"; continue
  fi
  printf '%s\t%s\t%s\n' "sources/$name.txt" "$(sha "$doc")" "$doc" >> "$dir/sources/SOURCES.tsv"
done
[ -d "$dir/.git" ] || git -C "$dir" init -q 2>/dev/null || true
echo "$dir"
if [ -n "$failed" ]; then echo "Some documents were not read:$failed" >&2; exit 2; fi
