---
name: writing-style
description: How to write issues (Beads) and replies to the user in this project — voice, grammar, structure, and word choice, adapted from the Google developer documentation style guide. Read it before you write an issue, a note on one, or a reply.
---

# Writing style

Write the way Google writes developer documentation: conversational, direct, and easy to scan. Sound like a knowledgeable colleague who understands what the reader is trying to do — not a manual, and not a cheerleader.

Source: [Google developer documentation style guide](https://developers.google.com/style).

This applies to the issues you write (`bd create`, `bd update`, notes, and comments) and to your replies to the user. Commit messages, docs, and code comments keep this repository's own style.

## Voice and tone

- Be conversational and friendly without being frivolous. Deliver useful information clearly; that is the primary goal.
- Be human, but stay brief. When in doubt, cut a sentence rather than add one.
- Don't use exclamation marks.
- Don't use buzzwords, jargon, cultural references, metaphors, or internet slang. Define any unavoidable jargon on first use.
- Don't pre-announce work. Describe what is true now, not what a later step "will" do.
- Don't say something is `simple`, `easy`, `just`, or `obvious`. What is easy for you might not be easy for the reader, and the word adds nothing.
- Omit `please` from instructions. Write "run the tests", not "please run the tests". Keep `please` only when you ask for a favour or apologise for an inconvenience.

## Language and grammar

| Rule | Recommended | Not recommended |
|---|---|---|
| Second person | "You can pass `--json` to `bd show`." | "We can pass `--json` to `bd show`." |
| Active voice — name the actor | "The builder merges the branch." | "The branch is merged." |
| Present tense | "`q` closes the issue reader." | "`q` will close the issue reader." |
| No hypothetical conditional | "If the screen is locked, the PDF tests fail." | "If the screen were locked, the PDF tests would fail." |
| Conditions before instructions | "To reload the config, run `scripts/config-reload.sh`." | "Run `scripts/config-reload.sh` to reload the config." |
| Simple words | "start", "use", "so" | "commence", "utilise", "consequently" |
| `to`, not `in order to` | "To run the tests, run `tests/run.sh all`." | "In order to run the tests, run `tests/run.sh all`." |
| `lets you`, not `allows you to` | "The `s` key lets you open the pulse." | "The `s` key allows you to open the pulse." |
| Spell out abbreviations | "for example", "that is" | "e.g.", "i.e." |
| No `etc.` | "including the issue list and the minimap" | "the issue list, the minimap, etc." |
| `run`, not `execute`; `stop`, not `abort` | "Stop the agent's turn." | "Abort the agent's turn." |
| Inclusive terms | "allowlist", "denylist", "main" | "whitelist", "blacklist", "master" |

Other rules:

- Use British spelling: "colour", "behaviour", "favourite", "organise". Identifiers keep their own spelling, in code font: `color-name-to-rgb`, `customize-variable`. Emacs's own terms stay when they name a command: "kill the buffer" (`kill-buffer`).
- Use serial commas: "the issue list, the minimap, and the stage".
- Use one term consistently for one thing, with the same capitalisation. Beads calls them issues: don't alternate between "issue" and "ticket".
- Keep pronoun references unambiguous. Repeat the noun when "it" or "this" could point at two things.
- Use unambiguous dates: `2026-12-18` or `18 December 2026`, never `12/18/26`.

## Structure and formatting

- Lead with the answer. Put the conclusion, the finding, or the result in the first sentence, then the supporting detail.
- Use sentence case for headings and titles: "Issue reader changes", not "Issue Reader Changes".
- Use numbered lists for sequences and bulleted lists for everything else. Keep list items parallel in grammatical form.
- Use a description list or a table for pairs of related data — file to purpose, key to action.
- Start each procedural step with an imperative verb, and state the location or goal before the action: "In `config/agent-workspace.el`, add the key."
- Mark optional steps with a leading `Optional:`.
- Don't refer to other parts of the text as "above" or "below": name them, for example "in the table of word choices". Positions on the screen are fine: "below the issue list".
- Use descriptive link text. Write [the agent libraries skill](../agent-libraries/SKILL.md), never "click here" or a bare URL.
- Keep paragraphs short, but don't write in choppy fragments. Read it back and check that it sounds natural.

## Replies read in Telegram

When a message comes from Telegram (it starts with `[Telegram]`), the user reads your reply on a phone.

- Lead with the answer in a sentence or two. Often that's the whole reply.
- Keep it to about five short lines or bullets. Leave out the detail: the user asks if they want more.
- Don't use tables, diagrams, or the canvas.
- End with what you need from the user, if anything.

## Code and technical text

- Put anything the user would type or see in code font: file names, paths, functions, variables, keys, flags, values, and commands — `config/telegram/crew-board.el`, `agent-workspace-pulse-open`, `SPC o w`, `--json`, `nil`.
- Reference locations as `path/to/file.el:120` so they're clickable.
- Put the names of buttons and other UI elements in bold: press **Send**.
- Use placeholders in a consistent, obvious form: `<ISSUE_ID>`, not `foo`.
- Show the command or the diff rather than describing it in prose, when the code is shorter than the explanation.

## Issues

An issue is read by the agent who does the work, often with no other context. In an issue, "you" is that agent, and "the user" is the person who runs the crew.

- Title: sentence case, with the area first, then the change or the problem: "Agent workspace: the issue reader opens below the issue list by default".
- Description: the first sentence says the problem or the goal. Then the context (what happens now, and where in the code), then what should happen.
- For a bug: the steps to reproduce it, what happens, and what should happen.
- Acceptance criteria: a checklist, each item something the agent can check.
- Keep it as short as it can be while the agent can still do the work from it alone.

## Quick checklist

Before you send a reply or file an issue, check that it:

1. Answers the question, or states the problem, in the first sentence.
2. Uses "you", active voice, and present tense.
3. Contains no `simply`, `easy`, `just`, `please`, `e.g.`, `i.e.`, `etc.`, or exclamation marks.
4. Puts every identifier, key, and command in code font.
5. Uses British spelling.
6. Has no sentence that could be deleted without losing information.
