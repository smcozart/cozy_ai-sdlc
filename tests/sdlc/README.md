# tests/sdlc: the test for `sdlc gate`, `board` and `learn`

Run `bash tests/sdlc/run.sh` (about 40 s), or add `--ablate` (about 5 min).

Nobody here grades their own work:
- `fixture/` is 70 refs of this repo's real history, plus 32 PRs, reviews, issues and check runs. It was built by one agent, along with `answer_key.json`, reasoned by hand from the spec.
- `plugin/sdlc/engine/` was written by a second agent from the spec alone. It never saw the key.
- `grade.py` only compares the engine's output with the key.

What the test checks:
- **The grade:** gate, queue, board, why, lessons, acceptance, check report and schedule all match the key, and no PR the key refuses would merge.
- **Ablation (`--ablate`):** switch off any one rule (`SDLC_OFF=read_coverage|head_match|merge_result|hold|queue|revert|once_per_pr`) and the grade must fail. That shows each rule earns its place.
- **Hold-list parity:** every `LANE_HOLD` path in `tests/validate.sh` is also in `.sdlc/config.json`. It stays until `LANE_HOLD` moves to the config.
- **`test_snapshot.py`:** cases for the GitHub reader, which the fixture doesn't cover. That reader is new code, written by the same agent as these cases, so it is the weakest link. Run `sdlc gate` against the live repo to check it.
