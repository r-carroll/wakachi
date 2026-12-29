# RubyKaigi 2027 CFP Proposal — Wakachi (draft)

Deadline: Jan 17, 2027 JST (submit by Jan 16 Eastern). Submit at https://cfp.rubykaigi.org/events/2027
Format: 30-minute talk, English, in-person in Miyazaki.

## Title options

1. **Wakachi: MeCab in Pure Ruby, Near FFI Speed** ← recommended
2. Replacing MeCab with Pure Ruby (and Matching It Sentence for Sentence)
3. A MeCab-Compatible Morphological Analyzer with No C Extension

## Abstract (short, for the form)

Japanese morphological analysis in Ruby usually means MeCab: a C++ library, a system
install, and an FFI or C-extension binding that breaks in containers, on new Ruby
versions, and anywhere you cannot ship native code. Wakachi is a MeCab-compatible
analyzer written in pure Ruby — standard library only, no C extension, no FFI. It reads
MeCab's IPADIC source dictionary and reproduces MeCab 0.996's output: on a public corpus
of 9,100 sentences, the segmentation is identical on every one and the features on all
but one, an exact-cost tie that also matches once the dictionary files are read in
MeCab's order. Built that way, it also matches MeCab byte for byte on 423,000 generated
sentences. With ZJIT it runs that corpus in 0.42s, against 0.33s for calling MeCab
itself through FFI. This
talk covers how: a compact trie in one sorted byte string, a lattice and Viterbi that
replicate MeCab's tie-breaking step by step, and where YJIT and ZJIT spend
their time on an integer- and array-heavy workload. Pure Ruby, it turns out, is close enough
to delete a native dependency.

## Details / outline for reviewers (30 min)

1. **The problem (3 min).** MeCab is infrastructure for Japanese text in Ruby, but it is
   a native dependency: system package, dictionary paths, encoding mismatches
   (EUC-JP source vs UTF-8), FFI bindings. What breaks, and where (containers, serverless,
   Windows, new Ruby releases).
2. **What "MeCab-compatible" actually requires (7 min).** Not just plausible tokenization —
   identical output. char.def / unk.def / matrix.def semantics, unknown-word handling
   (INVOKE / GROUP / LENGTH, max-grouping-size), space skipping, and the subtle part:
   candidate ordering so equal-cost Viterbi paths tie-break the same way MeCab does.
   Demo: `diff` against `mecab` is empty. Then the fuzzer: 423,000 generated sentences, and
   the one bug it found, U+FFFF, where MeCab reads past the end of its own character table
   and matching it means copying what it finds there.
3. **The data structures (8 min).** 325,871 dictionary surfaces in one sorted byte string,
   narrowed by two binary searches per input byte, zero substring allocation. One
   integer array for the connection matrix, one string for all features; dictionary compiled
   from IPADIC source to a Marshal image (0.06s load, 122MB RSS). Why allocation discipline matters more
   than algorithmic cleverness in Ruby.
4. **The JIT story (8 min).** Same corpus, M4, building a result per token: natto
   (FFI) 0.33s; Wakachi 0.58s YJIT, 0.42s ZJIT. Only counting tokens: MeCab in C++ 0.039s;
   Wakachi 3.4s interpreted. Where the time goes, where ZJIT
   gains over YJIT (about a quarter in the trie walk, the rest mostly in the Viterbi loop and
   adding nodes), what still hurts, and honest comparison with Suika (pure Ruby,
   3.4s with YJIT, so Wakachi is about 6x faster; same segmentation as MeCab on 8,325 of
   9,100 sentences vs Wakachi's 9,100).
5. **Limits and what's next (4 min).** No N-best, no user dictionaries, no UniDic yet;
   not thread-safe per Tagger; IPADIC licensing if you ship the dictionary. Roadmap to a
   released gem.

## Why this fits RubyKaigi

- A Ruby implementation/ecosystem talk with measured results, reproducible benchmarks
  (bench/RESULTS.md records machines, commands, raw outputs), and a public repo:
  https://github.com/r-carroll/wakachi
- Directly relevant to a Japanese audience: MeCab is *the* tokenizer; removing its native
  dependency from Ruby apps is a concrete ecosystem win.
- A real-world ZJIT workload report — integer loops, binary search, large arrays —
  beyond microbenchmarks.

## Speaker notes / to decide before submitting

- [ ] Confirm title (option 1 recommended: names the project, the claim, and the hook).
- [ ] Decide whether to mention Hanashi as the motivating application (a Japanese-learning
      app that needed tokenization without native deps) — one sentence in the abstract
      could ground it. Only if true to how it started; provenance/HISTORY.md says the code
      began inside another private repo.
- [ ] If a gem release lands before April, update "not yet a released gem."
- [ ] Submit early: reviewers give feedback on early submissions, with time to revise.
