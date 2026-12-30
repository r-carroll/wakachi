# Results

The sections up to "Change: image format 2" were recorded under the working name Kanaashi, before the move to
this repository. Their raw files
say `kanaashi` and give commit ids from the original repository; `../provenance/HISTORY.md`
maps them to commits here.

Numbers only, from two recorded runs: a shared cloud VM (the sections below) and a MacBook
Air M4 ([second run](#second-run-macbook-air-m4)). Raw outputs, the machine, versions, hashes
and every command are in `results/2026-12-27-cloud-xeon-4cpu/` and
`results/2026-12-27-m4-air-battery/`; inputs and licences are in `../provenance/SOURCES.md`.
Code: commit `4fed851` for the first run (recorded in `machine.txt`).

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
`--readdir` on the same directory reproduces MeCab's choice. Wakachi keeps sorted order as
the default so an image is the same on every machine (two compiles gave the same SHA-256,
`7faebbf9…894ca4`). Correction from the second run: that held only for the same source
folder name, because the image recorded the folder's name. It now records a SHA-256 of the
input files instead, and a test checks that a renamed folder gives identical bytes. A Mac,
a Linux container and a renamed copy now give the same bytes for each `iconv` setting
(`results/2026-12-27-image-determinism/hashes.txt`).

Before matching, 8 of 9,100 sentences differed because of one character: Ruby's EUC-JP
converter maps A1 BD to U+2014 EM DASH, glibc `iconv` (used by `mecab-dict-index`) maps it to
U+2015 HORIZONTAL BAR. 32 dictionary entries contain it. The compiler now follows `iconv`.

Conversational text (fillers, mixed English) is covered only by the invented
fixtures; no public conversational corpus was run.

## Speed (median of 5 passes)

| System | Corpus time | Chars/s | Tokens/s (MeCab count) | Sentences/s | vs MeCab |
| --- | --- | --- | --- | --- | --- |
| MeCab 0.996 (C++) | 0.188 s | 1,953,228 | 1,144,414 | 48,404 | 1× |
| Wakachi, ZJIT | 1.456 s | 252,178 | 147,754 | 6,249 | 7.7× slower |
| Wakachi, YJIT | 1.797 s | 204,390 | 119,754 | 5,065 | 9.6× slower |
| Wakachi, interpreter | 6.351 s | 57,823 | 33,879 | 1,433 | 33.8× slower |

- YJIT is 3.5× the interpreter on this loop; ZJIT is 4.4×. YJIT's five passes ranged
  1.67–1.81 s, ZJIT's 1.41–1.52 s.
- The interpreter row is the middle of three separate runs (medians 6.34, 6.35, 6.63 s). In
  a first recorded run on the same machine five minutes earlier (commit `5f32af5`), the
  interpreter's passes drifted from 7.5 s to 9.3 s while the JIT rows stayed within 2% of
  this run. That run was replaced by this one after a change to the image metadata (no
  change to the tagger) and its files were not kept.
- Wakachi allocates **0 objects per sentence** when only counting tokens
  (`Tagger#count_tokens`): the lattice is reused Integer arrays. `Tagger#tokenize` allocates
  13 / 49 / 253 objects for 13 / 37 / 204-character sentences, all for the result `Node`s.
- Not measured here: `natto`, Suika, flamegraphs (`stackprof` / `vernier`). None of those
  gems were installed. MeCab through its CLI was not timed, because printing dominates it.

## Load and memory

| | Wakachi | MeCab |
| --- | --- | --- |
| Compile from source | 6.9 s (`script/compile.rb`), image 54.1 MB (`Marshal`) | `mecab-dict-index`, not timed |
| Load | 0.437 s median of 5 fresh processes (warm page cache), 0.442 s median of 3 after dropping the page cache | 0.0018 s (`mmap`) |
| RSS after load + GC | 112 MB (Ruby alone after `require`: 15 MB) | — |
| Peak RSS over the corpus | 126 MB | 26.6 MB |
| Live heap slots after load | 418,174 | — |

YJIT does not change RSS noticeably here (112.2 MB vs 112.0 MB after load).

## What the numbers say

- Correctness came first and holds: a pure-Ruby lattice gives MeCab's output on every
  sentence tried, once the dictionary is read the way MeCab reads it.
- The trie is not the whole story. With 0 allocations per sentence, the remaining gap to
  MeCab is interpreted or JIT-compiled Integer work: about 8–10× with a JIT.
- Load is fast enough (under half a second) with a plain `Marshal` image of packed arrays.
  Suika's author reports 8.4 s → 5.7 s on a 2016 Mac; that was not re-measured
  here and the machines differ. The cost is RSS: 392,126 feature strings stay as Ruby
  objects. Every feature row in IPADIC is distinct (it carries the base form and reading),
  so interning saves nothing; packing features into one string would be the next RSS step.

## Second run: MacBook Air M4

Same corpus, dictionary source and protocol as above, plus `natto`, Suika and profiles.
Raw files: `results/2026-12-27-m4-air-battery/`. That folder was partly rerun and edited by
hand after the run; its `NOTES.md` lists what changed. The plugged-in run below was made
cleanly from commit `891d678`.

| | |
| --- | --- |
| Machine | MacBook Air (Mac16,13), Apple M4 (4 performance + 6 efficiency cores), 24 GB, macOS 27.0.1. **On battery** (35–37%), Low Power Mode off, fanless. Other apps open |
| Ruby | 4.1.0 (2026-12-25, revision 149c31e378), rbenv/ruby-build with `--enable-yjit --enable-zjit`, Rust 1.89 |
| MeCab | 0.996 (Homebrew), C++ API through `bench/mecab/mecab_count.cpp`, Apple clang 21 `-O2` |
| Gems | natto 1.2.0 (ffi 1.17.4), suika 0.3.3 (dartsclone 0.3.3), stackprof 0.2.28, vernier 1.13.1 |
| Oracle | `mecab-dict-index` from the pinned tarball (392,126 entries); its `iconv` maps EUC-JP A1 BD to U+2014 (see below) |

### Agreement

Same result as the first run: 9,100/9,100 identical surfaces; with features 9,099 in sorted
CSV order (the one exact-cost tie) and 9,100 in `readdir` order; fixtures 65/65.

Getting there needed one fix. macOS `iconv`, which Homebrew's `mecab-dict-index` uses, maps
EUC-JP A1 BD to U+2014 EM DASH, like Ruby's converter and unlike glibc (U+2015). The compiler
hard-coded glibc's choice, so on a Mac the first attempt gave 9,092/9,100 (raw files not kept; see `NOTES.md`): the same 8
sentences as the first run's iconv note, the other way round (`HA—FX16` and others). The
compiler now takes `iconv: :glibc | :macos` (`script/compile.rb --iconv=macos`), default
glibc, and `run_benchmarks.sh` asks the oracle which dash it holds and compiles to match
(`oracle_iconv` in `machine.txt`). So the MeCab "truth" for this character depends on the
platform MeCab's dictionary was built on.

### Speed (median of 5 passes)

| System | Corpus time | Chars/s | Tokens/s (MeCab count) | Sentences/s | vs MeCab |
| --- | --- | --- | --- | --- | --- |
| MeCab 0.996 (C++) | 0.042 s | 8,701,588 | 5,098,341 | 215,640 | 1× |
| natto 1.2.0 (FFI to libmecab), YJIT | 0.311 s | 1,180,730 | 691,801 | 29,260 | 7.4× slower |
| Wakachi, ZJIT | 0.406 s | 904,451 | 529,926 | 22,414 | 9.6× slower |
| Wakachi, YJIT | 0.550 s | 667,649 | 391,182 | 16,545 | 13.0× slower |
| Wakachi, interpreter | 3.698 s | 99,299 | 58,180 | 2,461 | 87.6× slower |
| Suika 0.3.3, YJIT | 3.396 s | 108,129 | 63,354 | 2,680 | 80.5× slower |
| Suika 0.3.3, interpreter | 6.924 s | 53,034 | 31,073 | 1,314 | 164× slower |

- Wakachi with ZJIT is 1.3× natto's time; with YJIT 1.8×. natto calls C++ MeCab but
  builds a Ruby node object per token through FFI, which costs it 7.4× over plain MeCab.
- Wakachi is 6.2× faster than Suika under YJIT (8.4× with ZJIT) and gives MeCab's output;
  Suika matches MeCab's surfaces on 8,325 of 9,100 sentences (91.5%) and gives 214,747 tokens.
  548 of the 775 differing sentences involve katakana runs that Suika keeps as one token
  (セキュリティホール, セントラル・リーグ) where MeCab splits them
  (`bench/suika_diff.rb`; output in `results/2026-12-27-m4-air-ac/suika-differences.txt`).
  Not investigated further.
- The JITs gain more here than on the Xeon: YJIT is 6.7× the interpreter (3.5× there),
  ZJIT 9.1× (4.4× there). The M4 is 3.3× faster than the Xeon on YJIT, 3.6× on ZJIT, 4.5× on
  MeCab, and 1.7× on the interpreter.
- MeCab's corpus pass is only about 40 ms, so its passes vary by up to 15% (0.0415–0.0486 s);
  the unkept first attempt gave a 0.0378 s median. Ratios against
  MeCab carry that noise (YJIT: 13.0× here, 14.6× against the earlier median).
- Wakachi's three interpreter runs: medians 3.658, 3.698, 3.809 s; the middle one is shown.
  JIT passes stayed within 7%.

### Load and memory

| | Wakachi | MeCab | natto | Suika |
| --- | --- | --- | --- | --- |
| Compile from source | 2.1 s, image 54.1 MB | not timed | — | ships its own dictionary |
| Load | 0.163 s (median of 5 fresh processes, warm cache) | 0.014 s | 0.050 s | 1.26 s (YJIT), 1.19 s (interpreter), including `require` |
| RSS after load + GC | 152 MB | — | 22.9 MB | 775 MB |
| Peak RSS over the corpus | 153–155 MB | 24.7 MB | not comparable* | 885 MB* |

\* `bench/others.rb` keeps MeCab's output for the agreement check in memory, so its peak
includes that; compare RSS after load instead. RSS is counted by macOS (`ps`, `getrusage`),
which differs from Linux's VmRSS; compare within one OS. Allocations per sentence are
unchanged: 0 for `count_tokens`; 13 / 49 / 253 objects for `tokenize`.

### Profiles (`bench/profile.rb`, stackprof wall mode, 200 µs, 3 corpus passes)

Self time by method. Text summaries: `profile-stackprof-{interpreter,yjit}.txt`.

| Method | Interpreter | YJIT |
| --- | --- | --- |
| `Tagger#run` (Viterbi: connect each new node to the nodes ending before it) | 39.4% | 56.9% |
| `Dictionary#each_prefix` (sorted-array trie walk) | 45.3% | 30.3% |
| `Tagger#add_node` | 3.9% | 6.8% |
| `Tagger#lookup` | 3.5% | 3.8% |
| `Tagger#char_info` | 2.6% | 1.2% |
| GC | 0% | 0% |

- With a JIT, the connection loop is the largest cost, not the trie. In the interpreter
  profile its hottest line is the cost sum `n_cost[l] + matrix[rc + base] + wcost` (10.0%).
- Line-level numbers under YJIT are skewed: 26.6% lands on `ends[x] = k`, a store after the
  inner loop, which takes 0.8% in the interpreter. YJIT reports 0 side exits on this
  workload; the samples belong to the inner loop, whose compiled code doesn't update the
  saved line number. Use method-level numbers with YJIT, and the interpreter for lines.
- `bench/profile.rb vernier …` writes a Firefox Profiler file for flamegraphs; not committed
  (size).

### Plugged in (`results/2026-12-27-m4-air-ac/`)

Rerun of `run_benchmarks.sh` on the same machine minutes later, on AC power (other apps
still open). Same image hashes, same agreement, same allocation counts. Medians:

| System | On battery | Plugged in | vs MeCab, plugged in |
| --- | --- | --- | --- |
| MeCab 0.996 (C++) | 0.042 s | 0.0387 s | 1× |
| natto 1.2.0, YJIT | 0.311 s | 0.317 s | 8.2× slower |
| Wakachi, ZJIT | 0.406 s | 0.428 s | 11.1× slower |
| Wakachi, YJIT | 0.550 s | 0.570 s | 14.7× slower |
| Wakachi, interpreter (middle of 3) | 3.698 s | 3.890 s | 100× slower |
| Suika 0.3.3, YJIT | 3.396 s | 3.388 s | 87.5× slower |
| Suika 0.3.3, interpreter | 6.924 s | 6.853 s | 177× slower |

- Power made no difference beyond run-to-run noise (Wakachi 4–5% slower plugged in, Suika
  and natto within 2%). MeCab's passes were steadier plugged in (all 0.0387–0.0388 s), so
  the ratios against MeCab are larger here; the battery run's MeCab median was the noisy one.
- The ratios between Ruby systems hold in both runs: Wakachi ZJIT 1.3–1.35× natto's time,
  YJIT 1.8×; Wakachi 5.9–6.2× faster than Suika under YJIT.
- One interpreter run (3.715 s) was quiet, the other two noisy (passes up to 4.58 s).
- For CFP figures: quote ratios between Ruby systems, which held, and give the
  ratio against MeCab as a range (about 10–15× with a JIT on this machine).

## Change: keep each node's right id in the lattice (commit `0006f23`)

The connection loop in `Tagger#run` read `n_tok[l]`, branched on BOS, then read
`tok_right[lt]` for every candidate. Now each node's right id is stored in `n_rc` when the
node is connected (BOS gets 0), and the loop reads `n_rc[l]`. Raw files:
`results/2026-12-27-viterbi-rc-ab/` (`script/compare_commits.sh`, before `aeb4c6d`, after
`0006f23`, 5 interleaved pairs per mode, MacBook Air M4 on AC power, same image `39dff9b4…`).

| Mode | Before (median of 5 run medians) | After | Change |
| --- | --- | --- | --- |
| YJIT | 0.564 s | 0.535 s | −5.1% |
| ZJIT | 0.413 s | 0.366 s | −11.4% |
| Interpreter | 3.719 s | 3.444 s | −7.4% |

- After was faster than before in every one of the 15 pairs.
- Output unchanged: 9,100/9,100 surfaces and 9,099 with features on UD (the known tie),
  65/65 fixtures, 23 tests passing (`agree-*-after.txt`, `tests-after.txt`).
- With ZJIT, Wakachi now takes about 1.15× natto's time on this machine (0.366 s against
  natto's 0.317 s in the plugged-in run, a different session).

## Change: image format 2, and `tokenize` timings (28 Dec 2026)

Features are now one NUL-separated string and the large integer arrays are packed binary in
the image. Raw files: `results/2026-12-28-image-format-2/` (before `ea270dd`, after
`c300b56`, 3 interleaved rounds, MacBook Air M4 on AC power, Ruby 4.1.0). Medians of the 3 runs:

| | Before | After |
| --- | --- | --- |
| Load | 0.173 s | 0.064 s |
| RSS after load + GC | 151 MB | 122 MB |
| Image size | 54.1 MB | 46.9 MB |
| Objects per `tokenize`, 13 / 37 / 204 characters | 13 / 49 / 253 | 19 / 73 / 379 |
| `tokenize`, YJIT | 0.566 s | 0.577 s (+1.9%) |
| `tokenize`, ZJIT | 0.414 s | 0.419 s (+1.2%) |

- Agreement is unchanged: 9,100/9,100 surfaces; with features 9,099 in sorted CSV order (the
  known tie) and 9,100 in `readdir` order.
- The Wakachi speeds in the sections above are for `count_tokens`, which builds no result
  objects. natto and Suika build a result per token, so those sections flatter Wakachi in
  that comparison. Like for like, natto (YJIT) took 0.330 s in this session: Wakachi's
  `tokenize` takes 1.27× natto's time with ZJIT and 1.75× with YJIT.
- Against Suika's 3.388 s under YJIT (the plugged-in run, a different session), `tokenize`
  under YJIT is 5.9× faster.

## Fuzzing against MeCab (28 Dec 2026)

`script/fuzz.rb` sends generated sentences through the `mecab` CLI and Wakachi and compares the
output byte for byte: mixed scripts, random dictionary words, spliced and edited corpus
sentences, runs around `max-grouping-size`, paragraphs of a few kB, and arbitrary code points.
Raw files: `results/2026-12-28-fuzz/` (`--readdir` image, so ties go MeCab's way).

- **423,000 of 423,000 sentences identical** (seeds 1–3, 9.4 million tokens), after one fix.
- The fix: for U+FFFF, MeCab reads one entry past its 65,535-entry character table. That is the
  end of `char.bin`, where the mapped page is zero-filled, so the character has no category and
  is never grouped. Wakachi used the entry for U+0000 and grouped it.
- Not covered: invalid UTF-8 (Wakachi raises), NUL, and sentences over 64 kB.

## Why ZJIT is faster than YJIT here (28 Dec 2026)

Raw files: `results/2026-12-28-zjit-profile/` (Apple M4, Ruby 4.1.0). Without a profiler
(`bench/phases.rb`, medians of 3 runs):

| | YJIT | ZJIT | Saved |
| --- | --- | --- | --- |
| Trie walk alone | 0.196 s | 0.160 s | 0.036 s |
| All of `count_tokens` | 0.529 s | 0.381 s | 0.148 s |

So about a quarter of ZJIT's gain is in the trie walk and three quarters elsewhere. stackprof
(200 µs, 3 passes; it slows both JITs, so compare shares) puts the difference in samples at:

| Method (self) | YJIT | ZJIT | Share of the gap |
| --- | --- | --- | --- |
| `Tagger#run` (Viterbi) | 6,481 | 4,909 | 56% |
| `Tagger#add_node` | 918 | 298 | 22% |
| `Dictionary#each_prefix` | 4,098 | 3,736 | 13% |
| Total | 12,321 | 9,522 | |

- Neither JIT is falling back to the interpreter: ZJIT took 234 side exits in 8 corpus passes.
- So the gain is in the code generated for the integer and array loops. The next section looks
  at that code.
- What ZJIT still does: 19 million `add_node` calls and 12 million writes to `count` through
  the `each_prefix` block's environment, per 8 passes. A trial that inlined both by hand cut
  `tokenize` by about 5% under ZJIT (0.431 to 0.409 s) and not measurably under YJIT, with
  identical output. Not adopted: it duplicates the trie walk for a small gain.

## What the machine code shows (29 Dec 2026)

Raw files: `results/2026-12-29-jit-machine-code/`. This is the code of the release build,
read out of the running process, with 10 s of 1 ms samples placed on it.

Per corpus pass, ZJIT retires 36% fewer instructions (8.48 against 13.22 billion) and takes
28% fewer cycles (1.71 against 2.37 billion), the same 28% as the wall-clock gap above.

**The main difference is Array access.** YJIT 4.1.0 calls a C function for every `Array#[]`
(`rb_yarv_ary_entry_internal`) and `Array#[]=` (`rb_ary_store`). ZJIT emits both inline and
calls `rb_ary_store` only for a frozen, shared or growing array. 27% of YJIT's samples are
inside those C functions and what they call; for ZJIT it is under 0.5%.

In the Viterbi inner loop, which runs 17.2 million times per pass, for one edge:

| | YJIT | ZJIT |
| --- | --- | --- |
| Instructions, including C callees | 216 | 164 |
| C calls | 4 | 0 |
| Array class checks | 4 | 1 |
| Local variables | read from and written to the VM stack | registers and spill slots |

Estimated parts of the 0.148 s gap (sample share × time from the section above):

| | YJIT | ZJIT | Saved | Share of the gap |
| --- | --- | --- | --- | --- |
| Array writes | 0.071 s | 0.012 s | 0.059 s | about 40% |
| Array reads | 0.144 s | 0.101 s | 0.043 s | about 30% |
| Everything else (locals, guards, calls) | | | 0.046 s | about 30% |

The figure for writes has a second, independent estimate: 2.37 million lattice nodes × 9
writes × the 2.8 ns difference per write in `bench/jit_ops.rb` gives 0.060 s. The split between
reads and everything else is softer, because samples can land a few instructions late.

`bench/jit_ops.rb` times one operation at a time (ns each):

| | YJIT | ZJIT |
| --- | --- | --- |
| `Array#[]=` | 3.66 | 0.84 |
| `Array#[]`, independent (includes an add) | 1.79 | 1.17 |
| `Array#[]`, each index read from the last | 2.04 | 2.62 |

- Inlining does not win everywhere. When each read needs the previous one, ZJIT is slower. A
  likely reason, not tested: it picks the length and data pointer with conditional selects, so
  the next address waits for all of them, where the C function branches and is predicted.
- ZJIT leaves work on the table. For one edge it reloads spilled array pointers 27 times and
  recomputes each array's length and data pointer on every read, though no array changes in
  that loop.
- It also re-checks that `matrix` is an Array on every edge, because nothing reads it before the
  loop. Reading `matrix[0]` first removes that check but changed the time by only about 1%,
  within noise, so it was not adopted.
- These results are for one program on one machine (Apple M4, arm64) and Ruby 4.1.0.
