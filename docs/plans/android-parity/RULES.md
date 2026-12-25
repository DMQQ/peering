# Android parity: rules for every worker

Goal: Android matches iOS 1:1 in features, layout and behaviour. The iOS source of truth is the current
working tree at `apple` (it has uncommitted changes; read it there,
never from git history, never edit it).

Lists: `session.md`, `connect.md`, `work.md` in this folder (absolute path
`docs/plans/android-parity/`).

## Do not guess
- Behaviour, size, timing, string or order unclear: read the iOS code, or the Mac host in `apple/PeeringHost`.
- Still unclear: skip the item and report it. Never invent.

## Decisions already made
- Same plan gate as iOS (the Android app is not released). A debug-only override may get past it; release
  builds must not.
- Onboarding uses the current iOS videos and photos.
- What iOS does not have, Android drops: the Sessions and FAQ tabs, the direct-touch and observe modes.
  Other Android-only extras (for example file multi-select): leave them and report them.
- No new third-party dependency (no ML Kit, no analytics, no push). Skip items that need one and report them.
- System chrome stays Android native.

## How to work
- Follow the existing structure. Files under about 300 lines, functions under about 40. One main type per file.
- Logic goes in `core:session` or `core:wire` (free of Android classes) with a failing test first. Tests must be
  able to fail for a real reason. Never weaken or delete a test to get green; a test of removed behaviour may go
  with the behaviour, and you say so.
- User-visible text goes in string resources, in every language the app already ships, taken from the iOS
  string catalogs where the string exists there.
- Design: `wiki/DESIGN.md`. No accent hue except the state blue (agent colour is allowed on the empty chat mesh).
  Cards are filled, not outlined.
- Never use em or en dashes, anywhere. Comments only for what code cannot say.
- Never read `.env`, keys, keystores, `google-services.json` or credentials.
- Edit only `android/` (and tick your list's items). Never touch `apple/`, `relay/`, `windows/`.

## Checking and committing
- From `android/`: `./gradlew :core:wire:test :core:session:test :core:ssh:test :core:sshj:test :core:quic:test
  :core:platform:testDebugUnitTest :app:testDebugUnitTest :app:assembleDebug`. All must pass before a commit.
- One commit per feature, `ALLOW_MAIN=1 git commit`, explicit paths only, one imperative line, no attribution,
  no push. Look at `git diff --staged` first. Never rewrite history, stash, reset or clean.
- Report: items done, items skipped with the reason, what was not verified. Under 30 lines.

## Batches
1. Foundation: every wire and session-core item (work.md W1 to W12, session.md item 1, wire parts of connect.md).
2. In parallel, separate git worktrees: (a) session screen, (b) connect, gate, onboarding, settings, (c) terminal and servers.
3. In parallel: (a) agents and hub, (b) files and share, (c) search, Apps panel, widgets and notifications.
4. Emulator pass over every screen, then the final report.
