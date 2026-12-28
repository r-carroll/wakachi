#!/usr/bin/env bash
# Before/after throughput for two commits of the tagger, interleaved so that
# drift on the machine hits both sides alike.
#
# Usage: script/compare_commits.sh RUBY IMAGE CORPUS REF_TOKENS BEFORE AFTER OUT [ROUNDS]
#   IMAGE       one compiled image, used by both commits (only valid when the
#               change does not touch the compiler or image format)
#   REF_TOKENS  MeCab's token count for CORPUS (215150 for ud-ja.txt)
#   BEFORE, AFTER  commits; each is checked out into a temporary worktree
#   ROUNDS      before/after pairs per JIT mode (default 3)
#
# Writes OUT/machine.txt, OUT/commands.txt, one JSON per run
# (MODE-ROUND-before|after.json, from bench/throughput.rb), and OUT/summary.txt.
set -euo pipefail
RUBY="$1"; IMAGE="$2"; CORPUS="$3"; REF="$4"; BEFORE="$5"; AFTER="$6"; OUT="$7"; ROUNDS="${8:-3}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
PREFIX="$(git -C "$HERE" rev-parse --show-prefix)" # empty at the repository root
WORK="$(mktemp -d)"
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
cleanup() {
  git -C "$REPO" worktree remove --force "$WORK/before" 2>/dev/null || true
  git -C "$REPO" worktree remove --force "$WORK/after" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

git -C "$REPO" worktree add -q --detach "$WORK/before" "$BEFORE"
git -C "$REPO" worktree add -q --detach "$WORK/after" "$AFTER"
mkdir -p "$OUT"

{
  echo "date_utc: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "before: $(git -C "$WORK/before" rev-parse HEAD)"
  echo "after: $(git -C "$WORK/after" rev-parse HEAD)"
  echo "script_commit: $(git -C "$HERE" rev-parse HEAD)$(git -C "$HERE" diff --quiet -- script/compare_commits.sh || echo ' (script dirty)')"
  echo "kernel: $(uname -srm)"
  if [ "$(uname -s)" = Darwin ]; then
    echo "os: macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
    echo "cpu: $(sysctl -n machdep.cpu.brand_string)"
    echo "power: $(pmset -g batt | head -1 | sed "s/Now drawing from //; s/'//g")"
    echo "low_power_mode: $(pmset -g | awk '/lowpowermode/ {print $2}')"
  else
    echo "os: $(. /etc/os-release && echo "$PRETTY_NAME")"
    echo "cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ //')"
  fi
  echo "ruby: $("$RUBY" -v)"
  echo "image_sha256: $(sha256 "$IMAGE")"
  echo "corpus_sha256: $(sha256 "$CORPUS")"
  echo "rounds: $ROUNDS"
} > "$OUT/machine.txt"

{
  echo "# for MODE in --yjit --zjit (none); for ROUND in 1..$ROUNDS; for SIDE in before after:"
  echo "\$ RUBY MODE WORK/SIDE/${PREFIX}bench/throughput.rb IMAGE CORPUS $REF > OUT/MODE-ROUND-SIDE.json"
} > "$OUT/commands.txt"

for mode in --yjit --zjit ""; do
  name="${mode#--}"; name="${name:-interpreter}"
  "$RUBY" $mode -e 1 2>/dev/null || continue
  for i in $(seq 1 "$ROUNDS"); do
    for side in before after; do
      "$RUBY" $mode "$WORK/$side/${PREFIX}bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF" > "$OUT/$name-$i-$side.json"
    done
  done
done

# Summary: per mode and side, the median of the per-run medians, and the
# change from before to after.
"$RUBY" -rjson -e '
  out = ARGV[0]
  runs = Dir[File.join(out, "*-*-*.json")].map do |f|
    mode, round, side = File.basename(f, ".json").split("-")
    [mode, round.to_i, side, JSON.parse(File.read(f))["median_s"]]
  end
  med = ->(xs) { s = xs.sort; s.size.odd? ? s[s.size / 2] : (s[s.size / 2 - 1] + s[s.size / 2]) / 2.0 }
  puts "mode         before_s  after_s  change   per-round medians (before -> after)"
  %w[yjit zjit interpreter].each do |mode|
    r = runs.select { _1[0] == mode }
    next if r.empty?
    b = r.select { _1[2] == "before" }.sort_by { _1[1] }.map(&:last)
    a = r.select { _1[2] == "after" }.sort_by { _1[1] }.map(&:last)
    mb, ma = med.(b), med.(a)
    pairs = b.zip(a).map { |x, y| "#{x}->#{y}" }.join(" ")
    printf("%-12s %8.3f %8.3f %+6.1f%%   %s\n", mode, mb, ma, (ma / mb - 1) * 100, pairs)
  end
' "$OUT" > "$OUT/summary.txt"
cat "$OUT/summary.txt"
