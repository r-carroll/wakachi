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
IMAGE="$WORK/ipadic.kanaashi"
IMAGE_RD="$WORK/ipadic-readdir.kanaashi"

{
  echo "date_utc: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "git_commit: $(git -C "$HERE" rev-parse HEAD)$(git -C "$HERE" diff --quiet -- . || echo ' (dirty)')"
  echo "kernel: $(uname -srm)"
  echo "os: $(. /etc/os-release && echo "$PRETTY_NAME")"
  echo "cpu: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ //')"
  echo "cpus: $(nproc)"
  echo "mem_total: $(grep MemTotal /proc/meminfo | awk '{print $2" kB"}')"
  echo "ruby: $("$RUBY" -v)"
  echo "ruby_yjit: $("$RUBY" --yjit -v)"
  echo "ruby_zjit: $("$RUBY" --zjit -v 2>&1 || echo unavailable)"
  echo "mecab: $(mecab -v)"
  echo "mecab_dict_index: $(mecab-config --libexecdir)/mecab-dict-index"
  echo "cxx: $(g++ --version | head -1)"
  echo "corpus_sha256: $(sha256sum "$CORPUS" | cut -d' ' -f1)"
  echo "fixtures_sha256: $(sha256sum "$HERE/test/fixtures/sentences.txt" | cut -d' ' -f1)"
  echo "golden_sha256: $(sha256sum "$HERE/test/fixtures/golden.mecab" | cut -d' ' -f1)"
} > "$OUT/machine.txt"

# commands.txt names the inputs instead of this machine's paths
run() {
  local c="$*"
  c="${c//$WORK/WORK}"; c="${c//$SRC/SOURCE_DIR}"; c="${c//$ORACLE/ORACLE_DIR}"; c="${c//$CORPUS/CORPUS}"; c="${c//$HERE/.}"
  echo "\$ $c" >> "$OUT/commands.txt"
  "$@"
}
: > "$OUT/commands.txt"

run "$RUBY" "$HERE/script/compile.rb" "$SRC" "$IMAGE" > "$OUT/compile-sorted.txt"
run "$RUBY" "$HERE/script/compile.rb" "$SRC" "$IMAGE_RD" --readdir > "$OUT/compile-readdir.txt"
echo "image_sha256_sorted: $(sha256sum "$IMAGE" | cut -d' ' -f1)" >> "$OUT/machine.txt"
echo "image_sha256_readdir: $(sha256sum "$IMAGE_RD" | cut -d' ' -f1)" >> "$OUT/machine.txt"

KANAASHI_IMAGE="$IMAGE" run "$RUBY" -I"$HERE/test" -e 'Dir[ARGV[0] + "/test/test_*.rb"].sort.each { require _1 }' "$HERE" > "$OUT/tests.txt" 2>&1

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
  echo '$ RUBY --yjit -e <time Kanaashi::Dictionary.load(IMAGE)>  # 5 warm, 3 cold' >> "$OUT/commands.txt"
  for i in 1 2 3 4 5; do "$RUBY" --yjit -e 'require ARGV[0]; t=Process.clock_gettime(Process::CLOCK_MONOTONIC); Kanaashi::Dictionary.load(ARGV[1]); puts (Process.clock_gettime(Process::CLOCK_MONOTONIC)-t).round(3)' "$HERE/lib/kanaashi.rb" "$IMAGE"; done
  if [ -w /proc/sys/vm/drop_caches ]; then
    echo "# cold page cache (echo 3 > /proc/sys/vm/drop_caches before each), seconds"
    for i in 1 2 3; do sync; echo 3 > /proc/sys/vm/drop_caches; "$RUBY" --yjit -e 'require ARGV[0]; t=Process.clock_gettime(Process::CLOCK_MONOTONIC); Kanaashi::Dictionary.load(ARGV[1]); puts (Process.clock_gettime(Process::CLOCK_MONOTONIC)-t).round(3)' "$HERE/lib/kanaashi.rb" "$IMAGE"; done
  fi
} > "$OUT/load.txt"

# Three interpreter runs: on a shared cloud VM the interpreter's passes vary
# far more than the JIT runs do.
for i in 1 2 3; do
  run "$RUBY" "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" > "$OUT/throughput-interpreter-$i.json"
done
run "$RUBY" --yjit "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" > "$OUT/throughput-yjit.json"
if "$RUBY" --zjit -e 1 2>/dev/null; then
  run "$RUBY" --zjit "$HERE/bench/throughput.rb" "$IMAGE" "$CORPUS" "$REF_TOKENS" > "$OUT/throughput-zjit.json"
fi
run "$RUBY" "$HERE/bench/memory.rb" "$IMAGE" > "$OUT/memory-interpreter.json"
run "$RUBY" --yjit "$HERE/bench/memory.rb" "$IMAGE" > "$OUT/memory-yjit.json"

g++ -O2 -o "$WORK/mecab_count" "$HERE/bench/mecab/mecab_count.cpp" $(mecab-config --libs)
run "$WORK/mecab_count" "$ORACLE" "$CORPUS" > "$OUT/throughput-mecab.json"

rm -rf "$WORK"
echo "wrote $OUT"
