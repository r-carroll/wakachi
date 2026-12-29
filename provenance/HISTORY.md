# History: from Kanaashi to Wakachi

Wakachi was started on 27 Dec 2026 in a folder (`kanaashi/`) of another repository, which is
private, under the working name Kanaashi. On the same day it was moved here with
`git subtree split --prefix=kanaashi`, which keeps every commit that touched the folder,
with new commit ids, and then renamed.

## What the rename changed

- Module `Kanaashi` → `Wakachi`; `lib/kanaashi*` → `lib/wakachi*`; `exe/kanaashi` →
  `exe/wakachi`; `KANAASHI_IMAGE` → `WAKACHI_IMAGE`; image files `*.kanaashi` → `*.wakachi`.
- The image format tag, `kanaashi-marshal-1` → `wakachi-marshal-1`. Images built before
  the rename will not load; rebuild them with `script/compile.rb`. Because the tag is inside
  the image, its SHA-256 changed. New hashes, identical on macOS and Linux and across Ruby
  3.4 and 4.1, are in `bench/results/2026-12-27-rename-image-hashes/`:
  - default (glibc): `a7e9b184…a030a97d` (was `1b321018…fb166500`)
  - `--iconv=macos`: `7ddf6b76…a3d7feaa` (was `39dff9b4…bb5e7238`)
- Tagging, the trie, the compiler and the benchmarks are otherwise unchanged.

## Image format 2 (28 Dec 2026)

The format tag is now `wakachi-marshal-2`: features are one NUL-separated string, and the
large integer arrays are packed binary. Format 1 images will not load; rebuild them with
`script/compile.rb`. The hashes above are for format 1. The new ones:

- default (glibc): `bcef9ba5…3a85dcba` (macOS, Ruby 3.3.7 and 4.1.0; CI checks it on Linux)
- `--iconv=macos`: `9b116848…a1eb96f5` (macOS, Ruby 4.1.0)

## Reading the recorded results

The folders under `bench/results/` dated before the rename are kept as they were written:
their commands, logs and JSON say `kanaashi`, and the commit ids in their `machine.txt` are
ids in the original repository. `bench/RESULTS.md` now says Wakachi in its prose. The
commits those ids name, and the same code here:

| Original id | Here | Used by |
| --- | --- | --- |
| `5f32af5` | `9ec5761` | an earlier cloud run, mentioned in `RESULTS.md` |
| `4fed851` | `ef42d02` | `results/2026-12-27-cloud-xeon-4cpu/` |
| `5c5b091` (dirty) | `1b37df1`, plus uncommitted changes (see that folder's `NOTES.md`) | `results/2026-12-27-m4-air-battery/` |
| `891d678` | `56101bb` | `results/2026-12-27-m4-air-ac/` |
| `aeb4c6d` | `2a59560` | `results/2026-12-27-viterbi-rc-ab/`, before |
| `0006f23` | `8d2ebe3` | `results/2026-12-27-viterbi-rc-ab/`, after |
| `bea2408` | `c473cca` | `results/2026-12-27-viterbi-rc-ab/`, script |

Each pair was matched by the tree id of the `kanaashi/` folder (`git rev-parse
ID:kanaashi` in the original repository), which equals the root tree of the commit here.
`5c5b091` is a merge commit that did not touch the folder, so its tree is `1b37df1`'s.

"The plan" in `provenance/SOURCES.md` and in older commit messages is the project plan for
the RubyKaigi 2027 proposal. It stays in the original repository and is not published.
