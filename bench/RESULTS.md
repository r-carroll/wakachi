# Results

Numbers only, from one recorded run. Raw outputs, the machine, versions, hashes and every
command are in `results/2026-12-27-cloud-xeon-4cpu/`; inputs and licences are in
`../provenance/SOURCES.md`. Code: commit `4fed851` (recorded in `machine.txt`).

## Machine and inputs

| | |
| --- | --- |
| Machine | Cloud VM, Intel Xeon @ 2.80 GHz, 4 vCPUs, 16 GB, Ubuntu 24.04.5, Linux 6.18 (shared host, not a quiet laptop) |
| Ruby | 4.1.0 (2026-12-25, revision 149c31e378), built from the `v4.1.0` tag with YJIT and ZJIT |
| MeCab | 0.996 (Ubuntu 0.996-14ubuntu4), C++ API through `bench/mecab/mecab_count.cpp`, g++ 13.3.0 `-O2` |
| Dictionary | IPADIC 2.7.0-20070801 source, SHA-256 `b62f527d…49e3523`; MeCab's copy compiled from the same tarball |
| Corpus | UD Japanese GSD + PUD raw sentences: 9,100 sentences, 367,207 characters, 1,072,962 bytes; MeCab gives 215,150 tokens |
| Protocol | Dictionary loaded once; 3 warmup passes; 5 timed passes; sentence by sentence; count best-path tokens; no output |

## Agreement with MeCab (same IPADIC)

| Set | Sentences | Exact surfaces | Exact surfaces + features | Segmentation F1 | POS 1–4 / base / reading |
| --- | --- | --- | --- | --- | --- |
| Invented fixtures (`test/fixtures`) | 65 | 65 | 65 | 1.0000 | 1.0000 / 1.0000 / 1.0000 |
| UD GSD + PUD, CSV files in sorted order (default) | 9,100 | 9,100 | 9,099 | 1.0000 | 1.0000 / 1.0000 / 1.0000 |
| UD GSD + PUD, CSV files in MeCab's `readdir` order | 9,100 | 9,100 | 9,100 | 1.0000 | 1.0000 / 1.0000 / 1.0000 |

The one difference is an exact tie. In `…とかなりお高い入館料…` two paths both cost 92,241
(MeCab `-N2` shows both): お as 動詞,非自立 or as 接頭詞,名詞接続. Which one wins depends on the
order of homograph tokens in the dictionary, and MeCab's `mecab-dict-index` reads the CSV
files in `readdir()` order, which depends on the file system. Compiling with
`--readdir` on the same directory reproduces MeCab's choice. Kanaashi keeps sorted order as
the default so an image is the same on every machine (two compiles gave the same SHA-256,
`7faebbf9…894ca4`).

Before matching, 8 of 9,100 sentences differed because of one character: Ruby's EUC-JP
converter maps A1 BD to U+2014 EM DASH, glibc `iconv` (used by `mecab-dict-index`) maps it to
U+2015 HORIZONTAL BAR. 32 dictionary entries contain it. The compiler now follows `iconv`.

The conversational line in the plan (fillers, mixed English) is covered only by the invented
fixtures; no public conversational corpus was run.

## Speed (median of 5 passes)

| System | Corpus time | Chars/s | Tokens/s (MeCab count) | Sentences/s | vs MeCab |
| --- | --- | --- | --- | --- | --- |
| MeCab 0.996 (C++) | 0.188 s | 1,953,228 | 1,144,414 | 48,404 | 1× |
| Kanaashi, ZJIT | 1.456 s | 252,178 | 147,754 | 6,249 | 7.7× slower |
| Kanaashi, YJIT | 1.797 s | 204,390 | 119,754 | 5,065 | 9.6× slower |
| Kanaashi, interpreter | 6.351 s | 57,823 | 33,879 | 1,433 | 33.8× slower |

- YJIT is 3.5× the interpreter on this loop; ZJIT is 4.4×. YJIT's five passes ranged
  1.67–1.81 s, ZJIT's 1.41–1.52 s.
- The interpreter row is the middle of three separate runs (medians 6.34, 6.35, 6.63 s). In
  a first recorded run on the same machine five minutes earlier (commit `5f32af5`), the
  interpreter's passes drifted from 7.5 s to 9.3 s while the JIT rows stayed within 2% of
  this run. That run was replaced by this one after a change to the image metadata (no
  change to the tagger) and its files were not kept.
- Kanaashi allocates **0 objects per sentence** when only counting tokens
  (`Tagger#count_tokens`): the lattice is reused Integer arrays. `Tagger#tokenize` allocates
  13 / 49 / 253 objects for 13 / 37 / 204-character sentences, all for the result `Node`s.
- Not measured here: `natto`, Suika, flamegraphs (`stackprof` / `vernier`). None of those
  gems were installed. MeCab through its CLI was not timed, because printing dominates it.

## Load and memory

| | Kanaashi | MeCab |
| --- | --- | --- |
| Compile from source | 6.9 s (`script/compile.rb`), image 54.1 MB (`Marshal`) | `mecab-dict-index`, not timed |
| Load | 0.437 s median of 5 fresh processes (warm page cache), 0.442 s median of 3 after dropping the page cache | 0.0018 s (`mmap`) |
| RSS after load + GC | 112 MB (Ruby alone after `require`: 15 MB) | — |
| Peak RSS over the corpus | 126 MB | 26.6 MB |
| Live heap slots after load | 418,174 | — |

YJIT does not change RSS noticeably here (112.2 MB vs 112.0 MB after load).

## What the numbers say about the plan

- Correctness came first and holds: a pure-Ruby lattice gives MeCab's output on every
  sentence tried, once the dictionary is read the way MeCab reads it.
- The trie is not the whole story. With 0 allocations per sentence, the remaining gap to
  MeCab is interpreted or JIT-compiled Integer work: about 8–10× with a JIT.
- Load is fast enough (under half a second) with a plain `Marshal` image of packed arrays.
  The plan quotes Suika's author at 8.4 s → 5.7 s on a 2016 Mac; that was not re-measured
  here and the machines differ. The cost is RSS: 392,126 feature strings stay as Ruby
  objects. Every feature row in IPADIC is distinct (it carries the base form and reading),
  so interning saves nothing; packing features into one string would be the next RSS step.
