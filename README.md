# Kanaashi (working name)

A MeCab-compatible Japanese morphological analyzer in pure Ruby: standard library only, no C
extension, no FFI. This is the build for the RubyKaigi 2027 proposal in
`docs/research/rubykaigi-2027-pure-ruby-japanese-tokenizer.md`. The plan puts the gem in its
own repository; it starts here so the first pieces can be reviewed next to the plan, and the
folder has no dependency on the rest of Hanashi (`git subtree split --prefix=kanaashi` lifts
it out with its history).

Status (27 Dec 2026), against the plan's session list:

| Session | State |
| --- | --- |
| Mon 28 Dec, spec and oracle | Done: pinned IPADIC, MeCab oracle built from it, golden file for 65 invented sentences. No gem skeleton or CI yet |
| Tue 29 – Thu 31 Dec, def files, lexicon, compact trie | Done |
| Fri 1 Jan, matrix | Done |
| Sat 2 Jan, lattice + Viterbi | Done, including MeCab's tie order |
| Sun 3 Jan, unknown words | Done (INVOKE, GROUP, LENGTH, max-grouping-size, spaces) |
| Mon 4 Jan, packed layout | Mostly: struct-of-arrays lattice, packed token arrays, reused buffers, `Marshal` image. Features are still one String each |
| Tue 5 Jan, CLI + agreement harness | Done: `exe/kanaashi`, `script/agree.rb` |
| Wed 6 Jan, correctness pass | Nothing left to fix on the sets tried |
| Thu 7 Jan, throughput and memory | Done: MeCab, `natto`, Suika and Kanaashi (interpreter, YJIT, ZJIT), on the cloud VM and a MacBook Air M4 (on battery; rerun plugged in before quoting) |
| Fri 8 Jan, profiles | First pass: stackprof by method, interpreter and YJIT (`bench/profile.rb`). With YJIT the Viterbi connection loop is 57%, the trie 30%. No flamegraph committed |

Measured results are in `bench/RESULTS.md`; every source, version and licence is in
`provenance/SOURCES.md`.

## What works

- `char.def`, `unk.def`, `matrix.def`, `dicrc` and the 26 IPADIC CSV files, read from the
  **source** dictionary (EUC-JP), compiled to packed arrays and saved as a `Marshal` image.
- A compact trie (the plan's Option C): one sorted byte string of all 325,871 distinct
  surfaces, narrowed with two binary searches per input byte. No substring allocation.
- Lattice and Viterbi following MeCab 0.996 step by step, including space skipping,
  `INVOKE` / `GROUP` / `LENGTH` unknown words, `max-grouping-size`, and MeCab's candidate
  order, so equal-cost ties go the same way.
- `kanaashi tokenize` prints MeCab's default format; `diff` against `mecab` is empty on the
  fixtures.

Not yet: N-best, partial parsing, user dictionaries, UniDic, a compiled-`sys.dic` loader, the
double-array (Option B) stretch branch, gem packaging, CI.

## Try it

```sh
script/fetch_ipadic.sh vendor-dic                      # download + SHA-256 check
ruby script/compile.rb vendor-dic/mecab-ipadic-2.7.0-20070801 ipadic.kanaashi   # add --iconv=macos to match Homebrew MeCab
echo すもももももももものうち | ruby exe/kanaashi tokenize -d ipadic.kanaashi
KANAASHI_IMAGE=ipadic.kanaashi ruby -Itest -e 'Dir["test/test_*.rb"].each { require_relative _1 }'
```

```ruby
require_relative "lib/kanaashi"
tagger = Kanaashi::Tagger.new(Kanaashi::Dictionary.load("ipadic.kanaashi"))
tagger.tokenize("海外でも人気が高まっています。").map { |n| [n.surface, n.feature] }
puts tagger.parse("昨日 Zoom で話した。")   # mecab-compatible text
```

Reuse one `Tagger`; loading the image is the slow step (about 0.4 s). A `Tagger` keeps its
lattice buffers between sentences, so it is not thread-safe; use one per thread.

## Reproduce the results

```sh
script/fetch_ipadic.sh vendor-dic
script/build_oracle.sh vendor-dic/mecab-ipadic-2.7.0-20070801 oracle   # needs MeCab
script/fetch_corpus.sh corpus
script/run_benchmarks.sh "$(command -v ruby)" vendor-dic/mecab-ipadic-2.7.0-20070801 oracle corpus/ud-ja.txt bench/results/DATE-MACHINE
```

Use a Ruby built with YJIT. `run_benchmarks.sh` records the machine, versions, hashes and
every command next to the raw outputs.

## Layout

```
lib/kanaashi/char_table.rb   char.def -> code point table (MeCab CharInfo bit layout)
lib/kanaashi/compiler.rb     source dictionary -> packed arrays
lib/kanaashi/dictionary.rb   packed arrays, compact trie, Marshal image
lib/kanaashi/tagger.rb       lookup (dictionary + unknown words), lattice, Viterbi
exe/kanaashi                 tokenize, dict-compile, dict-info
script/                      fetch, oracle, compile, agreement, benchmark runner
bench/                       throughput, memory, MeCab C++ baseline, results
test/                        unit tests, toy dictionary, invented sentences, golden file
provenance/SOURCES.md        where every input came from
```

## Licence notes

IPADIC is under NAIST-2003 / ICOT terms and is not vendored; anything that ships it must
include its `COPYING`. The benchmark corpus is CC BY-SA and is rebuilt by script rather than
committed. The code's own licence is Ryan's to choose before the repository goes public.
