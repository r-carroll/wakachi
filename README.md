# Wakachi

A MeCab-compatible Japanese morphological analyzer in pure Ruby: standard library only, no C
extension, no FFI. It reads MeCab's IPADIC source dictionary and gives MeCab 0.996's output,
sentence for sentence.

The name is from 分かち書き *wakachigaki*, writing Japanese with spaces between words, which
is the first thing a tokenizer does (MeCab calls that output mode `-Owakati`).

Status (27 Dec 2026): not yet a released gem.

- **Correctness:** same output as MeCab (surface and features) on all 9,100 sentences of a
  public corpus and on 65 invented test sentences.
- **Speed** on a MacBook Air M4, for the 9,100-sentence corpus: MeCab 0.039 s; `natto` (Ruby
  calling MeCab through FFI) 0.32 s; Wakachi 0.37 s with ZJIT, 0.54 s with YJIT, 3.4 s
  interpreted; Suika (pure Ruby) 3.4 s with YJIT, matching MeCab on 8,325 sentences.
- **Load:** 0.16 s for the dictionary image on the M4; 152 MB RSS after load.

Measured results, with the machines, commands and raw outputs, are in `bench/RESULTS.md`.
Every source, version and licence is in `provenance/SOURCES.md`. The code was started inside
another (private) repository under the working name Wakachi; `provenance/HISTORY.md` says
what that means for the recorded results.

## What works

- `char.def`, `unk.def`, `matrix.def`, `dicrc` and the 26 IPADIC CSV files, read from the
  **source** dictionary (EUC-JP), compiled to packed arrays and saved as a `Marshal` image.
- A compact trie: one sorted byte string of all 325,871 distinct
  surfaces, narrowed with two binary searches per input byte. No substring allocation.
- Lattice and Viterbi following MeCab 0.996 step by step, including space skipping,
  `INVOKE` / `GROUP` / `LENGTH` unknown words, `max-grouping-size`, and MeCab's candidate
  order, so equal-cost ties go the same way.
- `wakachi tokenize` prints MeCab's default format; `diff` against `mecab` is empty on the
  fixtures.

Not yet: N-best, partial parsing, user dictionaries, UniDic, a compiled-`sys.dic` loader, a
double-array trie, a released gem.

## Try it

```sh
script/fetch_ipadic.sh vendor-dic                      # download + SHA-256 check
ruby script/compile.rb vendor-dic/mecab-ipadic-2.7.0-20070801 ipadic.wakachi   # add --iconv=macos to match Homebrew MeCab
echo すもももももももものうち | ruby exe/wakachi tokenize -d ipadic.wakachi
WAKACHI_IMAGE=ipadic.wakachi ruby -Itest -e 'Dir["test/test_*.rb"].each { require_relative _1 }'
```

```ruby
require_relative "lib/wakachi"
tagger = Wakachi::Tagger.new(Wakachi::Dictionary.load("ipadic.wakachi"))
tagger.tokenize("海外でも人気が高まっています。").map { |n| [n.surface, n.feature] }
puts tagger.parse("昨日 Zoom で話した。")   # mecab-compatible text
```

Reuse one `Tagger`; loading the image is the slow step (0.16–0.4 s, by machine). A `Tagger` keeps its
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
lib/wakachi/char_table.rb   char.def -> code point table (MeCab CharInfo bit layout)
lib/wakachi/compiler.rb     source dictionary -> packed arrays
lib/wakachi/dictionary.rb   packed arrays, compact trie, Marshal image
lib/wakachi/tagger.rb       lookup (dictionary + unknown words), lattice, Viterbi
exe/wakachi                 tokenize, dict-compile, dict-info
script/                      fetch, oracle, compile, agreement, benchmark runner
bench/                       throughput, memory, MeCab C++ baseline, results
test/                        unit tests, toy dictionary, invented sentences, golden file
provenance/SOURCES.md        where every input came from
```

## Licence

The code is MIT (`LICENSE`). IPADIC is under NAIST-2003 / ICOT terms and is not vendored;
anything that ships it must include its `COPYING`. The benchmark corpus is CC BY-SA and is
rebuilt by script rather than committed. The agreement reports and Suika comparisons under
`bench/results/` quote a few of its sentences and words, by line number in `ud-ja.txt`; the
treebanks they come from (UD Japanese GSD and PUD) and their licences are in
`provenance/SOURCES.md`.
