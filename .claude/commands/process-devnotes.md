---
description: Fix the problems in new F1 dev notes (.devnotes/), one commit per note
argument-hint: "[note name, e.g. 2026-12-17_14-03-22]  (default: every new note)"
---

Process the developer notes that the in-game F1 dev chat saved in `.devnotes/` (see
`game/src/dev/devchat.lua`). Each note is a pair: `<stamp>.json` (the note, `status`, `context`
and recent output) and `<stamp>.png` (the frame on screen when F1 was pressed, without the chat).

Follow CLAUDE.md throughout: its hard rules apply to every fix.

## Which notes

- If `$ARGUMENTS` names a note, process just that one. Otherwise process every note whose
  `status` is `"new"`, oldest first (file names sort by time).
- Never touch notes marked `processed`, `in-progress` or `needs-info`. Never delete notes.
- If there are none, say so and stop.

Before starting, run `git status --porcelain`. If there are uncommitted changes that aren't
yours, leave them alone: you'll stage only the files of each fix, never `git add -A`.

## For each note, one at a time

1. **Claim it.** Set `"status": "in-progress"` in its JSON, so it's never picked up twice
   (edit it with python3's json module, keeping `indent=2`, `sort_keys=True`, `ensure_ascii=False`).
2. **Understand it.** Read the JSON and **look at the PNG with the Read tool**. Use the context:
   - `screen` (title, play, inventory, map, shrine...), `floor`, `seed`, `turn`, `player`, `monstersInView`
   - `recentLog` (the game's message log) and `recentOutput` (print/error lines)
   - for `"kind": "crash"`: `error` and `traceback`.
3. **Decide.** If the note is unclear, isn't a code problem, or would need a design decision
   from the owner, don't guess. Set `"status": "needs-info"`, add a one-line `"question"`, and move on.
4. **Find and fix** the cause. Drawing lives in `game/src/ui/` (mostly `render.lua`), rules in
   `game/src/core/`, screens and input in `game/main.lua`. Keep the fix as small as the problem.
   If you touch core logic, add or extend a unit test in `tests/`.
5. **Verify**, as CLAUDE.md requires before every commit:
   - `luajit tests/run.lua`
   - `luajit tests/sim.lua 100` (about 6 minutes; run it in the background and poll if needed)
   - `tools/build_trimui.sh`
   - If anything visible changed, take a screenshot of that screen and **look at it**:
     `tools/screenshot.sh /tmp/x.png <screen> <turn> <seed>` (add `--floor N`, `--sel N` as needed).
     Compare it with the note's PNG.

   If you can't make it pass, revert your edits to those files (`git checkout -- <files>`), set
   `"status": "needs-info"` with a `"question"` saying what went wrong, and move on.
6. **Commit just this fix**, staging only the files you changed (`.devnotes/` is gitignored and
   never committed). Message:

   ```
   Dev note: <the note, shortened to about 60 characters>

   Note <stamp>: "<the full note, verbatim>"
   Seen on: <screen>, floor <floor>, seed <seed>, turn <turn>

   <one to three lines: what was wrong and what changed>
   ```

   End it with any attribution lines your environment asks for. Don't bump the version or
   write a changelog entry: one note is one commit, so `git revert <sha>` undoes it cleanly.
7. **Close the note.** In its JSON set `"status": "processed"`, and add:
   - `"summary"`: what you changed, in a sentence or two
   - `"commit"`: the short sha
   - `"files"`: the files changed
   - `"processedAt"`: the date and time.

## At the end

Don't push; the developer decides when. Report one line per note (the note, then fixed with its
short sha, or needs-info with the question), and remind the developer that
`git revert <sha>` undoes any one fix.
