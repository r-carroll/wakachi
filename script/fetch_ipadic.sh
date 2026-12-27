#!/usr/bin/env bash
# Downloads the IPADIC 2.7.0-20070801 source tarball, checks its SHA-256 and
# unpacks it into DEST (default: ./vendor-dic, which is gitignored).
#
# The canonical download is a Google Drive link on MeCab's site
# (https://taku910.github.io/mecab/). Debian and Ubuntu mirror the identical
# file as their "orig" tarball; Homebrew pins the Debian copy to the same
# SHA-256 (provenance/SOURCES.md). Either mirror below works.
set -euo pipefail
DEST="${1:-vendor-dic}"
SHA256="b62f527d881c504576baed9c6ef6561554658b175ce6ae0096a60307e49e3523"
FILE="mecab-ipadic_2.7.0-20070801+main.orig.tar.gz"
URLS=(
  "https://deb.debian.org/debian/pool/main/m/mecab-ipadic/$FILE"
  "http://archive.ubuntu.com/ubuntu/pool/universe/m/mecab-ipadic/$FILE"
)
mkdir -p "$DEST"
cd "$DEST"
if [ ! -f "$FILE" ]; then
  for u in "${URLS[@]}"; do curl -fsSL -o "$FILE" "$u" && break || rm -f "$FILE"; done
fi
echo "$SHA256  $FILE" | sha256sum -c -
tar -xzf "$FILE"
echo "source dictionary: $DEST/mecab-ipadic-2.7.0-20070801"
