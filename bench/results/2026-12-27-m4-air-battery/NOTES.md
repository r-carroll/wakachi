# How this folder was made

Read this before reusing these files. The plugged-in run (`../2026-12-27-m4-air-ac/`) was
made cleanly from commit `891d678`; this one was not.

- **Code.** `machine.txt` says `5c5b091 (dirty)`: the run used uncommitted changes. They were
  committed in `891d678`, but some changes were made between this run and that commit:
  - `bench/others.rb` gained `rss_kb_after_load_and_gc`;
  - `run_benchmarks.sh` started replacing the Ruby path in `commands.txt`;
  - `bench/profile.rb` was added.

  The tagger, compiler and other benchmark scripts were the same as in `891d678`.
- **Files replaced after the run.** The three `throughput-natto-yjit.json` and
  `throughput-suika-*.json` files were overwritten by manual reruns with the newer
  `others.rb` (listed at the end of `commands.txt`). Their reference file was
  `mecab -d ORACLE_DIR < CORPUS`, the same command the script uses.
- **Files added after the run.** The `profile-stackprof-*.txt` files come from
  `bench/profile.rb`, run after the suite on an image with the same SHA-256 as this run's
  (`39dff9b4…`).
- **Hand edits.** In `commands.txt`, the Ruby binary's absolute path was replaced with `RUBY`.
  In `compile-*.txt`, the temporary directory was replaced with `WORK/`. Both were done with
  `sed`. The script now does this itself.
- **An earlier run that wasn't kept.** A first attempt in this folder, before the `iconv`
  fix, gave 9,092/9,100 exact surfaces + features. Its MeCab baseline had a 0.0378 s median.
  It was deleted when the folder was rerun with the fix, so those two numbers in
  `../../RESULTS.md` have no raw files behind them.
