# Sources, versions and licences

Everything Wakachi was built, checked and measured against on 27 Dec 2026. Each entry says
where it came from, how it was pinned, and how it was checked. Nothing here is vendored into
the repository except the invented fixture sentences and MeCab's output for them.

Written before the rename from Kanaashi (`HISTORY.md`); "the plan" is the project plan for the
RubyKaigi 2027 proposal, which is not published.

## Dictionary: IPADIC 2.7.0-20070801 (source form)

| Item | Value |
| --- | --- |
| File | `mecab-ipadic_2.7.0-20070801+main.orig.tar.gz`, 12,208,105 bytes |
| SHA-256 | `b62f527d881c504576baed9c6ef6561554658b175ce6ae0096a60307e49e3523` |
| Downloaded from | `http://archive.ubuntu.com/ubuntu/pool/universe/m/mecab-ipadic/` (Ubuntu's copy of Debian's orig tarball). `deb.debian.org` was not reachable from the build machine |
| Cross-check | Homebrew's `mecab-ipadic` formula pins the Debian URL to the same SHA-256 (read 27 Dec 2026 from `Homebrew/homebrew-core`, `Formula/m/mecab-ipadic.rb`; the formula notes the canonical download is MeCab's Google Drive link) |
| Contents | 26 CSV files, 392,126 rows; `matrix.def` 1316 × 1316; 11 character categories; 40 unknown-word templates; EUC-JP throughout |
| Licence | NAIST-2003 with ICOT terms (`COPYING`, SHA-256 `fca02d9a…a972099`). Redistribution must carry the notice and the NO WARRANTY section. Wakachi does not vendor the dictionary; `script/fetch_ipadic.sh` downloads and checks it |

SHA-256 of the definition files inside the tarball (so a different copy can be spotted):

```
dd0733bf57e3d9f918a4e4c63ff946913ee3f47155967a55e8c7ba8c0a640c97  char.def
236d9cdd13df8931f68d86bcea0d521d08974fcc9115e02368d36a9d42e3a210  unk.def
49b0c1cd5a30ef70a61b9b5ba3e0a333fe1030346f6dae45e88dba325e28251d  matrix.def
add6bb131a75e69478961ea59712541ace3779f7c5daa4da80d281f097c9d4d1  dicrc
```

### Why the oracle is built from this tarball, not from a distro package

Ubuntu 24.04's `mecab-ipadic-utf8` (2.7.0-20070801+main-3) reports **392,127** entries in
`mecab -D`, one more than the source. Its Debian changelog (2.1, 20 Apr 2019) adds a patch,
`0001-new-Japanese-era-reiwa-entry.patch`, that adds 令和. It changes output: `令和元年`
is 令 / 和 / 元年 with the pinned source and 令和 / 元年 with the Ubuntu package. Agreement
numbers here are against a MeCab dictionary compiled from the pinned tarball with
`script/build_oracle.sh` (`mecab -D`: size 392126, left/right size 1316). Two builds of the
oracle from separate unpacks produced byte-identical `sys.dic` files.

## MeCab (the oracle and the speed baseline)

| Item | Value |
| --- | --- |
| Binary | Ubuntu 24.04 packages `mecab`, `mecab-utils`, `libmecab2`, `libmecab-dev`, all 0.996-14ubuntu4 (`mecab -v`: `mecab of 0.996`) |
| Dictionary compiler | `/usr/lib/mecab/mecab-dict-index -d SRC -o OUT -f euc-jp -t utf-8` |
| Source read for the algorithm | `taku910/mecab` on GitHub, commit `61b90ba6e669dc2d7d533d4a80d206f3b31d52b1` (22 Feb 2025). Files followed line by line: `tokenizer.cpp` (`lookup`, `ADDUNKNWON`), `viterbi.cpp` (`viterbi`, `connect`), `char_property.cpp` / `.h` (`compile`, `encode`, `CharInfo`, `seekToOtherType`), `ucs.h` (`utf8_to_ucs2`), `connector.cpp` / `.h` (`compile`, `cost`), `dictionary.cpp` (`compile`), `utils.cpp` (`enum_csv_dictionaries`), `common.h` (`DEFAULT_MAX_GROUPING_SIZE 24`) |
| Licence | MeCab is GPL / LGPL / BSD triple-licensed. Wakachi copies no MeCab code; it reimplements the behaviour and cites the functions above |

## Ruby

| Item | Value |
| --- | --- |
| Version | `ruby 4.1.0 (2026-12-25 revision 149c31e378) +PRISM [x86_64-linux]` |
| Source | `ruby/ruby` tag `v4.1.0`, commit `149c31e378308005379fb8ccaf649426ebb7a5e1` (git clone through the session's proxy). The release tarball host `cache.ruby-lang.org` was not reachable, so the published tarball SHA-256 (`8376efd7…a0236` for `.tar.xz`, from `ruby/www.ruby-lang.org` `_data/releases.yml`) could not be compared |
| Build | `./autogen.sh && ./configure --prefix=/opt/ruby-4.1.0 --enable-yjit --enable-zjit --disable-install-doc && make -j4 && make install`, with `rustc 1.91.1` (Ubuntu package `rustc-1.91`) |
| JIT check | `ruby -e 'p RubyVM::YJIT.enabled?'` → `false`; `ruby --yjit …` → `true`; `ruby --zjit …` → ZJIT on. YJIT is off unless asked for, as the plan says |
| Also tested | System Ruby 3.3.6 (no YJIT): all tests pass |

## Benchmark corpus (public, not committed)

`script/fetch_corpus.sh` rebuilds it from two Universal Dependencies treebanks at pinned
commits, keeping only the `# text = ` lines (raw sentences):

| Treebank | Commit | Licence | Text |
| --- | --- | --- | --- |
| `UniversalDependencies/UD_Japanese-GSD` (dev, test, train) | `c662dc96ed5ee5ac0fc8b5e44261557e431f50e6` | CC BY-SA 4.0 | Japanese Wikipedia sentences |
| `UniversalDependencies/UD_Japanese-PUD` (test) | `cf69c5c100e8dfd2439f6e97924188db83ae39d7` | CC BY-SA 3.0 | News and Wikipedia sentences (Google, via CoNLL 2017 PUD) |

Result: `ud-ja.txt`, 9,100 sentences, 1,072,962 bytes, 367,207 characters (code points, excluding newlines), SHA-256
`9827ba2e7031dcece8355eaea130a7f88d54e2fe9d8f42a33d7c15b2d0cc5555`. MeCab gives 215,150
tokens on it.

This stands in for the plan's Livedoor news / Wikipedia corpus. Livedoor
(`rondhuit.com`) and Hugging Face were not reachable from the build machine. The plan's
target was ≥ 1 MB and ≥ 10k sentences: this corpus meets the size and is 900 sentences
short. It is written text; no conversational public corpus was used (plan cut 2).

## Fixtures (committed)

- `test/fixtures/sentences.txt`: 65 sentences written for this repo (the plan's Appendix A
  plus edge cases: spaces, tabs, full-width and half-width forms, Greek, Cyrillic, emoji,
  a supplementary-plane kanji, fillers, mixed English). Not from any call or published text.
  SHA-256 `6504259b877b96d891bd4d6499db82635b99d3d0d46d0d1c5bc178a2abd8b812`.
- `test/fixtures/golden.mecab`: `mecab -d ORACLE < sentences.txt`, with the oracle above.
- `test/fixtures/toy/`: a 7-word dictionary with invented ids and costs, for unit tests.

## Installed on the build machine only

Ubuntu packages `mecab`, `mecab-ipadic-utf8`, `libmecab-dev`, `autoconf`, `bison`,
`libyaml-dev`, `libssl-dev`, `libffi-dev`, `zlib1g-dev`, `libreadline-dev`, `libgmp-dev`,
`rustc-1.91`. No Ruby gems were installed: Wakachi and its benchmarks use the standard
library only. `natto`, Suika, `benchmark-ips`, `memory_profiler`, `stackprof` and `vernier`
were not installed, so those comparisons and profiles are not in these results.

## Second run: MacBook Air M4 (27 Dec 2026, `results/2026-12-27-m4-air-battery/`)

| Item | Value |
| --- | --- |
| Ruby | 4.1.0 (revision 149c31e378), built by ruby-build 20261226 through rbenv with `RUBY_CONFIGURE_OPTS="--enable-yjit --enable-zjit"`, rustc 1.89.0 |
| MeCab | Homebrew `mecab` 0.996; oracle built with its `mecab-dict-index` from the same pinned tarball (`mecab -D`: size 392126, left/right size 1316). Homebrew's own `mecab-ipadic` was not used |
| iconv | macOS `iconv` maps EUC-JP A1 BD to U+2014, glibc to U+2015, so this oracle differs from the Linux one in 32 entries. Wakachi was compiled with `--iconv=macos` to match |
| Gems (Ruby 4.1.0) | `natto` 1.2.0 (BSD) with `ffi` 1.17.4 (BSD-3-Clause); `suika` 0.3.3 (BSD-3-Clause; bundles its own IPADIC) with `dartsclone` 0.3.3 (BSD-2-Clause); `stackprof` 0.2.28 (MIT); `vernier` 1.13.1 (MIT); licences as the gemspecs state them; `benchmark-ips` 2.15.1 and `memory_profiler` 1.1.0 (installed, not used yet). Benchmarks only. Wakachi's `lib/` still uses the standard library only. `bench/rss.rb` uses Fiddle on macOS; Fiddle 1.1.9 is a bundled gem in Ruby 4.1 (ships with Ruby, but is not a default gem) |
| Inputs | IPADIC tarball and corpus fetched with the scripts; both SHA-256 checks passed |
| Linux check | Docker image `ruby@sha256:99bc83f8c9df265e93b92afda71c3a01af9e826b51208383c48619c1e57ef109` (`ruby:3.4-slim`, linux/arm64, Ruby 3.4.13), used only to compile images and compare hashes (`results/2026-12-27-image-determinism/`) |
| Notes | The battery run's folder was partly rerun and hand-edited; see its `NOTES.md` |

