# RubyKaigi 2027 CFP Proposal — Wakachi (draft)

Deadline: Jan 17, 2027 JST (submit by Jan 16 Eastern). Submit at https://cfp.rubykaigi.org/events/2027
Format: 30-minute talk, English, in-person in Miyazaki.

## Title options

1. **Wakachi: MeCab in Pure Ruby, Near FFI Speed** ← recommended
2. Replacing MeCab with Pure Ruby (and Matching It Sentence for Sentence)
3. A MeCab-Compatible Morphological Analyzer with No C Extension

## Abstract (for the form)

Kept under 600 characters, the limit the form has had in past years. Check the live form.

Tokenizing Japanese in Ruby usually means MeCab, a C++ library, behind FFI. Wakachi does it in pure Ruby: no C extension, no FFI. Its segmentation matches MeCab on all 9,100 sentences of a public corpus, and its full output on 423,000 generated ones, down to a character where MeCab reads past the end of its own table. With ZJIT it takes 1.3x the time of calling MeCab through FFI. I will show how: a trie in one sorted string, a lattice that allocates nothing, a Viterbi search that breaks ties as MeCab does, and the machine code that makes ZJIT 28% faster than YJIT on it.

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
   Wakachi 3.4s interpreted. Then why ZJIT is 28% faster than
   YJIT here, from the machine code of the hot loops: YJIT 4.1 calls a C function for every
   `Array#[]` and `Array#[]=`, ZJIT emits both inline, and that is roughly 70% of the gap
   (an estimate from samples). Where inlining loses: reads that each wait for the last one
   are slower under ZJIT. What ZJIT still leaves on the table (reloaded pointers, array
   lengths recomputed on every read), and an honest comparison with Suika (pure Ruby,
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
- A real ZJIT workload explained down to the instructions, with findings about YJIT and ZJIT
  that apply to any array-heavy Ruby, not only to Japanese text.
- Where it came from: Wakachi started inside Hanashi, a Japanese-learning app I am building.
  (Pitch only; the talk is about Ruby.)

## Speaker notes / to decide before submitting

- [ ] Confirm title (option 1 recommended: names the project, the claim, and the hook).
- [x] Hanashi: one line in the pitch, not in the title or abstract.
- [ ] Check the live form's character limits for title and abstract.
- [ ] If a gem release lands before April, update "not yet a released gem."
- [ ] Submit early: reviewers give feedback on early submissions, with time to revise.
