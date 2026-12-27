#!/usr/bin/env bash
# Public benchmark corpus: the raw sentences ("# text = " lines) of two
# Universal Dependencies treebanks, at pinned commits. Not committed here
# (CC BY-SA); this script rebuilds it and checks the hash.
#   UD_Japanese-GSD  CC BY-SA 4.0  Japanese Wikipedia sentences
#   UD_Japanese-PUD  CC BY-SA 3.0  news and Wikipedia sentences
# Output: DEST/ud-ja.txt, 9,100 sentences, 1,072,962 bytes.
set -euo pipefail
DEST="${1:-corpus}"
mkdir -p "$DEST/src"
fetch() {
  local repo="$1" sha="$2"
  if [ ! -d "$DEST/src/$repo" ]; then
    git -C "$DEST/src" init -q "$repo"
    git -C "$DEST/src/$repo" fetch -q --depth 1 "https://github.com/UniversalDependencies/$repo" "$sha"
    git -C "$DEST/src/$repo" checkout -q FETCH_HEAD
  fi
  test "$(git -C "$DEST/src/$repo" rev-parse HEAD)" = "$sha"
}
fetch UD_Japanese-GSD c662dc96ed5ee5ac0fc8b5e44261557e431f50e6
fetch UD_Japanese-PUD cf69c5c100e8dfd2439f6e97924188db83ae39d7
for f in "$DEST"/src/UD_Japanese-GSD/ja_gsd-ud-{dev,test,train}.conllu "$DEST"/src/UD_Japanese-PUD/ja_pud-ud-test.conllu; do
  grep '^# text = ' "$f" | sed 's/^# text = //'
done > "$DEST/ud-ja.txt"
echo "9827ba2e7031dcece8355eaea130a7f88d54e2fe9d8f42a33d7c15b2d0cc5555  $DEST/ud-ja.txt" | sha256sum -c -
