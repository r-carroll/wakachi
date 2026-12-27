#!/usr/bin/env bash
# Builds the MeCab reference dictionary from the same pinned source that
# Kanaashi compiles, so the oracle and Kanaashi read identical entries.
# Don't use a distribution's prebuilt mecab-ipadic-utf8 as the oracle:
# Debian/Ubuntu patch in a 令和 entry (392,127 entries, not 392,126).
#
# Usage: script/build_oracle.sh SOURCE_DIR OUT_DIR
# mecab-dict-index ships with MeCab (Ubuntu: /usr/lib/mecab/mecab-dict-index,
# Homebrew: $(mecab-config --libexecdir)/mecab-dict-index).
set -euo pipefail
SRC="$1"; OUT="$2"
INDEX="$(mecab-config --libexecdir)/mecab-dict-index"
mkdir -p "$OUT"
"$INDEX" -d "$SRC" -o "$OUT" -f euc-jp -t utf-8
cp "$SRC/dicrc" "$OUT/"
mecab -d "$OUT" -D
