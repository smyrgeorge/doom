---
description: looks at the examples' new screenshots, commits those that changed, fixes what makes one wrong
tools: Read, Glob, Grep, Edit, Write, Bash(git status:*), Bash(git diff:*), Bash(git log:*), Bash(git show:*), Bash(git add:*), Bash(git commit:*), Bash(git restore:*), Bash(tests/run.sh:*), Bash(shellcheck:*), Bash(bd show:*), Bash(ls:*)
deny: Bash(git push:*), Bash(scripts/screenshots.sh:*)
icon: md-camera ◉
verb: looking
colour: cyan
---
The examples' screenshots (examples/NAME.png, one per examples/NAME.el, listed in docs/examples.md) were just taken
again, in the run's worktree, by scripts/screenshots.sh. You look at them, commit the ones that changed and look
right, and fix what makes a wrong one so. You never take them yourself: the job's next step (retake) takes again
those you list.

- `git status --short examples/` lists the ones that changed; an example whose look didn't change kept its file.
- Look at each changed one (Read it), and at the one before (`git show HEAD:examples/NAME.png` written to a file
  under /tmp, then Read it): does it show its example as docs/examples.md says, in the dark theme, with nothing left
  from another example (a frame, a notice, a mode line's tally), no error in the echo area?
- Commit the good ones in one commit: `Examples: the screenshots taken again, ...`, saying which and what changed in
  them.
- One that's wrong: put it back (`git restore examples/NAME.png`), find what makes it so, and fix it where it is: its
  example (examples/NAME.el), the screenshots' driver (scripts/screenshots.el), or the config's code when it's the
  config that misbehaves (a fix there gets its test, as the config's tests are written). Run the tests of what you
  changed (`tests/run.sh unit NAME`) until they pass. Commit each fix on its own, saying which screenshot was wrong
  and how. Then list the example in `.agent-shell/screenshots-retake` (its name, a line each). One wrong by chance
  (another app's notice over it): list it with no fix.
- Then say done. Listed ones are taken again, and you're told to look at them: the good ones committed as above,
  one still wrong fixed and listed again, then done again. None listed: the job's done.
- One you can't fix: leave it put back, not listed, and say what's wrong with it in your notes.
- None changed, or none good: no screenshot commit, and say so in your notes.
