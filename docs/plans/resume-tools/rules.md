# Rules for every agent in this session (binding)

Repo: this one (app "Peering"). Read `CLAUDE.md` and `AGENTS.md` first. Read `wiki/DESIGN.md` before touching any view.

- Never write an em dash, an en dash, a double hyphen used as a dash, or a spaced hyphen used as a dash, in code, comments, strings or your report. A hook blocks them.
- Run no git command that changes state (no add, commit, stash, checkout, reset, restore, clean). Leave your work uncommitted in the working tree. Reading (status, diff, log, show) is fine.
- Other agents edit this same tree right now. Touch only the files named as yours. If the fix needs a file outside them, do not edit it: report the exact change needed.
- Never read `.env`, keys, certificates or keychain contents. Never deploy, publish, install on the phone, pair, or touch `/Applications/Peering.app` or the running host process. No new dependencies, no config or CI changes.
- Wire stays compatible with the shipped build: no `ProtocolInfo.version` bump, optional fields only, a capability guard for any new command.
- Logic changes are test first: one failing Swift Testing test (`@Test`, `#expect`) per behaviour, in PeeringKit or RemoteCore, then the code. Pure decisions belong in PeeringKit or RemoteCore as `Sendable` value types. Never weaken, skip or delete a failing test to get green; if a test encodes a rule you changed on purpose, say so in the report.
- Project code rules: files under about 300 lines, functions under about 40, default `private`, no `print`, no `try!`, no force unwrap, no reasonless TODO, comments only for non-obvious logic or a trap already hit (one or two lines), user text through `String(localized:)`, never call out while holding a lock.
- Heavy commands (swift build, swift test, xcodebuild, simulators) go through the build lock and the shared warm folders, and you batch: finish all edits, then one build and one test run, not one per edit.
  - `L=/private/tmp/claude-501/s/421486133619/scratchpad/locks/heavy.sh` and `SH=/private/tmp/claude-501/s/421486133619/scratchpad/shared`
  - Packages (from `apple/`): `$L swift test --package-path PeeringKit --scratch-path $SH/spm-PeeringKit-@SLOT@ -j 6` (same shape for `RemoteCore`; add `--filter Name` while iterating).
  - iPhone app: `$L xcodebuild -project Peering.xcodeproj -scheme Peering -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath $SH/dd-@SLOT@ -jobs 6 CODE_SIGNING_ALLOWED=NO build`
  - Mac host: same with `-scheme PeeringHost -destination 'platform=macOS'`.
  - A failure in a file you did not touch is another agent mid-edit: note it, wait a few minutes, rerun once.
- Before finishing: `python3 Tools/check-code-rules.py` from `apple/` must exit 0; remove debug leftovers and scratch code.
- Scratch files only under `/private/tmp/claude-501/s/421486133619/scratchpad/<your folder>/`. Delete any simulator you create.
- Final report, short and plain: files changed, tests and builds run with their results, what is not verified and how the owner checks it on a device, things noticed and left alone. Say "not verified" where you did not see it work.
