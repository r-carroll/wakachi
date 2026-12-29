#!/usr/bin/env bash
# Runs every measurement in bench/RESULTS.md and writes raw outputs to OUT.
#
# Usage: script/run_benchmarks.sh RUBY SOURCE_DIR ORACLE_DIR CORPUS OUT
#   RUBY        a CRuby built with YJIT (and ZJIT, if you want that column)
#   SOURCE_DIR  IPADIC source (script/fetch_ipadic.sh)
#   ORACLE_DIR  MeCab dictionary built from SOURCE_DIR (script/build_oracle.sh)
#   CORPUS      ud-ja.txt (script/fetch_corpus.sh)
#   OUT         results directory, e.g. bench/results/2026-12-27-cloud-xeon
set -euo pipefail
RUBY="$1"; SRC="$2"; ORACLE="$3"; CORPUS="$4"; OUT="$5"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
mkdir -p "$OUT"
IMAGE="$WORK/ipadic.wakachi"
IMAGE_RD="$WORK/ipadic-readdir.wakachi"
CXX="${CXX:-c++}"
OS="$(uname -s)"
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

{
  echo "date_utc: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "git_commit: $(git -C "$HERE" rev-parse HEAD)$(git -C "$HERE" diff --quiet -- . || echo ' (dirty)')"
  echo "kernel: $(uname -srm)"
  if [ "$OS" = Darwin ]; then
    echo "os: macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
    echo "cpu: $(sysctl -n machdep.cpu.brand_string) ($(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || echo ?) performance + $(sysctl -n hw.perflevel1.physicalcpu 2>/dev/null || echo ?) efficiency cores)"
    echo "cpus: $(sysctl -n hw.ncpu)"
    echo "mem_total: $(( $(sysctl -n hw.memsize) / 1024 )) kB"
    echo "power: $(pmset -g batt | head -1 | sed "s/Now drawing from //; s/'//g")"
    echo "low_power_mode: $(pmset -g | awk '/lowpowermode/ {print $2}')"
  else
    echo "os: $(. /etc/os-release && echo "$PRETTY_NAME")"
    echo "cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ //')"
    echo "cpus: $(nproc)"
    echo "mem_total: $(grep MemTotal /proc/meminfo | awk '{print $2" kB"}')"
  fi
  echo "ruby: $("$RUBY" -v)"
  echo "ruby_yjit: $("$RUBY" --yjit -v)"
  echo "ruby_zjit: $("$RUBY" --zjit -v 2>&1 || echo unavailable)"
  echo "mecab: $(mecab -v)"
  echo "mecab_dict_index: $(mecab-config --libexecdir)/mecab-dict-index"
  echo "cxx: $("$CXX" --version | head -1)"
  echo "corpus_sha256: $(sha256 "$CORPUS")"
  echo "fixtures_sha256: $(sha256 "$HERE/test/fixtures/sentences.txt")"
  echo "golden_sha256: $(sha256 "$HERE/test/fixtures/golden.mecab")"
} > "$OUT/machine.txt"

# commands.txt names the inputs instead of this machine's paths
run() {
  local c="$*"
  c="${c//$RUBY/RUBY}"; c="${c//$WORK/WORK}"; c="${c//$SRC/SOURCE_DIR}"; c="${c//$ORACLE/ORACLE_DIR}"; c="${c//$CORPUS/CORPUS}"; c="${c//$HERE/.}"
  echo "\$ $c" >> "$OUT/commands.txt"
  "$@"
}
: > "$OUT/commands.txt"

# mecab-dict-index converts EUC-JP with the system iconv, which maps A1 BD to
# U+2015 (glibc) or U+2014 (macOS). Ask the oracle which one it holds and
# compile Wakachi the same way, so both read identical entries.
if printf '\xe2\x80\x94\n' | mecab -d "$ORACLE" | head -1 | grep -q $'\t記号,一般'; then ICONV=macos; else ICONV=glibc; fi
echo "oracle_iconv: $ICONV" >> "$OUT/machine.txt"

run "$RUBY" "$HERE/script/compile.rb" "$SRC" "$IMAGE" --iconv=$ICONV > "$OUT/compile-sorted.txt"
run "$RUBY" "$HERE/script/compile.rb" "$SRC" "$IMAGE_RD" --readdir --iconv=$ICONV > "$OUT/compile-readdir.txt"
for f in "$OUT"/compile-*.txt; do sed "s#$WORK/#WORK/#g" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; done
echo "image_sha256_sorted: $(sha256 "$IMAGE")" >> "$OUT/machine.txt"
echo "image_sha256_readdir: $(sha256 "$IMAGE_RD")" >> "$OUT/machine.txt"

WAKACHI_IMAGE="$IMAGE" run "$RUBY" -I"$HERE/test" -e 'Dir[ARGV[0] + "/test/test_*.rb"].sort.each { require _1 }' "$HERE" > "$OUT/tests.txt" 2>&1

echo '$ mecab -d ORACLE_DIR < CORPUS > WORK/ud-ja.mecab' >> "$OUT/commands.txt"
mecab -d "$ORACLE" < "$CORPUS" > "$WORK/ud-ja.mecab"
for img in sorted:"$IMAGE" readdir:"$IMAGE_RD"; do
  name="${img%%:*}"; path="${img#*:}"
  run "$RUBY" "$HERE/script/agree.rb" "$path" "$HERE/test/fixtures/sentences.txt" "$HERE/test/fixtures/golden.mecab" --show 20 > "$OUT/agree-fixtures-$name.txt" || true
  run "$RUBY" "$HERE/script/agree.rb" "$path" "$CORPUS" "$WORK/ud-ja.mecab" --show 20 > "$OUT/agree-ud-$name.txt" || true
done
REF_TOKENS="$(grep -cv '^EOS$' "$WORK/ud-ja.mecab")"

# Image load time in fresh processes: 5 runs with the page cache warm, then
# 3 runs after dropping the page cache (root only; skipped otherwise).
{
  echo "# warm page cache, seconds"
  echo '$ RUBY --yjit -e <time Wakachi::Dictionary.load(IMAGE)>  # 5 warm, 3 cold' >> "$OUT/commands.txt"
  for i in 1 2 3 4 5; do "$RUBY" --yjit -e 'require ARGV[0]; t=Process.clock_gettime(Process::CLOCK_MONOTONIC); Wakachi::Dictionary.load(ARGV[1]); puts (Process.clock_gettime(Process::CLOCK_MONOTONIC)-t).round(3)' "$HERE/lib/wakachi.rb" "$IMAGE"; done
  if [ "$OS" = Darwin ] && [ "$(id -u)" = 0 ]; then
    echo "# cold page cache (purge before each), seconds"
    for i in 1 2 3; do sync; purge; "$RUBY" --yjit -e 'require ARGV[0]; t=Process.clock_gettime(Process::CLOCK_MONOTONIC); Wakachi::Dictionary.load(ARGV[1]); puts (Process.clock_gettime(Process::CLOCK_MONOTONIC)-t).round(3)' "$HERE/lib/wakachi.rb" "$IMAGE"; done
  elif [ -w /proc/sys/vm/drop_caches ]; then
    echo "# cold page cache (echo 3 > /proc/sys/vm/drop_caches before each), seconds"
    for i in 1 2 3; do sync; echo 3 > /proc/sys/vm/drop_caches; "$RUBY" --yjit -e 'require ARGV[0]; t=Process.clock_gettime(Process::CLOCK_MONOTONIC); Wakachi::Dictionary.load(ARGV[1]); puts (Process.clock_gettime(Process::CLOCK_MONOTONIC)-t).round(3)' "$HERE/lib/wakachi.rb" "$IMAGE"; done
  fi
} > "$OUT/load.txt"

# Three interpreter runs: on a shared cloud VM the interpreter's passes vary
# far more than the JIT runs do.
for i in 1 2 3; do
  run "$RUBY" "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" > "$OUT/throughput-interpreter-$i.json"
done
run "$RUBY" --yjit "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" > "$OUT/throughput-yjit.json"
run "$RUBY" --yjit "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" tokenize > "$OUT/throughput-tokenize-yjit.json"
if "$RUBY" --zjit -e 1 2>/dev/null; then
  run "$RUBY" --zjit "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" > "$OUT/throughput-zjit.json"
  run "$RUBY" --zjit "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" tokenize > "$OUT/throughput-tokenize-zjit.json"
fi
run "$RUBY" "$HERE/bench/memory.rb" "$IMAGE" > "$OUT/memory-interpreter.json"
run "$RUBY" --yjit "$HERE/bench/memory.rb" "$IMAGE" > "$OUT/memory-yjit.json"

"$CXX" -O2 -o "$WORK/mecab_count" "$HERE/bench/mecab/mecab_count.cpp" $(mecab-config --cflags --libs) 2>/dev/null
run "$WORK/mecab_count" "$ORACLE" "$CORPUS" > "$OUT/throughput-mecab.json"

# The other Ruby options, if their gems are installed for RUBY.
if "$RUBY" -e 'require "natto"' 2>/dev/null; then
  run "$RUBY" --yjit "$HERE/bench/others.rb" natto "$ORACLE" "$CORPUS" "$WORK/ud-ja.mecab" > "$OUT/throughput-natto-yjit.json"
fi
if "$RUBY" -e 'require "suika"' 2>/dev/null; then
  run "$RUBY" --yjit "$HERE/bench/others.rb" suika "$ORACLE" "$CORPUS" "$WORK/ud-ja.mecab" > "$OUT/throughput-suika-yjit.json"
  run "$RUBY" "$HERE/bench/others.rb" suika "$ORACLE" "$CORPUS" "$WORK/ud-ja.mecab" > "$OUT/throughput-suika-interpreter.json"
fi

rm -rf "$WORK"
echo "wrote $OUT"
