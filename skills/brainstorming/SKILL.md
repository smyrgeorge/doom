---
name: brainstorming
description: >-
  Keep a board of notes beside the conversation while the user brainstorms with you: ideas, open questions, what's
  decided, next steps, as cards on an Agent UI canvas of its own, updated every turn, saved to a file per topic. Use
  when the user works an idea, a design, a plan or a decision out with you over several turns, or asks for a board.
---

# A brainstorm's board

Needs Agent UI: the canvas in your session's pane, and its `agent-ui` command (your system prompt says where). Read
the agent-ui skill's SKILL.md first (the command, the types); this one is how to keep a board with it.

When the user works something out with you over several turns (an idea, a design, a plan, a decision to take), keep a
**board** beside the conversation: a wall of notes on a canvas of its own, `--canvas board`, where they see where the
thinking stands while they keep talking: the ideas on the table, the questions still open, what's decided, what's
next. Start it without asking, on the turn the brainstorm starts (or when the user asks for one), and update it on
**every turn** after, until it ends. Not for a quick question, nor for the work that follows: a plan you carry out goes
in `steps` on your own canvas, as ever.

## Its layout

The same ids on every board, so each turn changes it in place. Top to bottom:

- `head`, a `stats`: its `title` the topic; a figure per lane, its cards' count, `change` what this turn did
  (`+2`), none where it did nothing. Its `actions` (3 at most): the moves that would help now (answer the open
  questions, write it up).
- `lanes`, a `panel` (`"layout": "row"`, `"border": false`) of lanes, each a `panel` with `"dividers": true` holding
  the cards: `ideas` (💡 Ideas), `questions` (❓ Open questions), `decided` (✅ Decided); `risks` (⚠ Risks) and
  `parked` (🅿 Parked) once something's there. Four lanes at most: in a narrow pane, a row stacks.
- What the talk has a shape for, each a component of its own under the lanes: options weighed, a `table` (an option a
  row, a criterion a column); a flow, an architecture, a `mermaid`; figures, a `chart`; an API, `code`.
- `next`, a `steps` (`"close": false`): what's to do once it's settled.
- `appendix`, last, a `panel` (`📎 Appendix`, `"dividers": true`) of sections: the detail a card has no room for, the
  cards pointing to it ([Its appendix](#its-appendix)).

Name the canvas after the topic: `agent-ui title --canvas board 'Board: offline sync'`.

```sh
agent-ui show --canvas board '{"id":"head","type":"stats","title":"Offline sync for the mobile app","figures":[{"label":"Ideas","value":2,"change":"+2","face":"warning"},{"label":"Open questions","value":1,"change":"+1","face":"accent"},{"label":"Decided","value":1,"change":"+1","face":"success"}],"actions":[{"label":"Answer the questions","prompt":"On the open questions: "}]}'
agent-ui show --canvas board '{"id":"lanes","type":"panel","layout":"row","border":false,"children":[{"id":"ideas","type":"panel","title":"💡 Ideas","dividers":true,"children":[{"id":"crdt","type":"markdown","title":"✦ CRDTs for notes","markdown":"Merge with no server round trip; Automerge is mature.","actions":[{"label":"Comment","prompt":"On the idea crdt (CRDTs for notes): "},{"label":"Expand","prompt":"Expand the idea crdt (CRDTs for notes).","submit":true},{"label":"Go with it","prompt":"Go with the idea crdt (CRDTs for notes).","submit":true},{"label":"Drop","prompt":"Drop the idea crdt (CRDTs for notes).","submit":true}]},{"id":"outbox","type":"markdown","title":"✦ An outbox","markdown":"Writes kept on the phone, sent in order once online.","actions":[{"label":"Comment","prompt":"On the idea outbox (An outbox): "},{"label":"Expand","prompt":"Expand the idea outbox (An outbox).","submit":true},{"label":"Go with it","prompt":"Go with the idea outbox (An outbox).","submit":true},{"label":"Drop","prompt":"Drop the idea outbox (An outbox).","submit":true}]}]},{"id":"questions","type":"panel","title":"❓ Open questions","dividers":true,"children":[{"id":"conflicts","type":"markdown","title":"✦ Who wins a conflict?","markdown":"The last write, or ask the user?","actions":[{"label":"Answer","prompt":"On the question conflicts (Who wins a conflict?): "},{"label":"Suggest one","prompt":"Suggest an answer to the question conflicts (Who wins a conflict?).","submit":true}]}]},{"id":"decided","type":"panel","title":"✅ Decided","dividers":true,"children":[{"id":"scope","type":"markdown","title":"✦ Notes only, first","markdown":"Attachments later.","actions":[{"label":"Comment","prompt":"On the decision scope (Notes only, first): "},{"label":"Reopen","prompt":"Reopen the decision scope (Notes only, first).","submit":true}]}]}]}'
```

## Its cards

A card is a `markdown`: its `title` a few words (the user's own, when they said it), its `markdown` a line or two.
One thing a card. Its id a word from it (`crdt`, `outbox`), kept when it moves to another lane.

- **✦ before the title of each card this turn added or changed**; the next turn takes it off (an `update` of its
  `title`). The user sees at a glance what their last message changed.
- **→ A1**: a card whose subject has a section in the appendix ends with its link ([Its appendix](#its-appendix)).
- **Decided is the user's.** A card goes there when they decided it, or agreed to it; what you propose is an idea
  until then.
- A question answered leaves `questions`: its answer becomes a card in `decided` (or `ideas`).
- A board is where the thinking stands, not its transcript: merge cards that say the same; a lane past six or so,
  merge or park the weakest. Drop what the user dropped (or park it, if it may come back).
- **Its buttons** (`actions`), by its lane, each prompt naming the card (what it is, its id, its title without ✦):
  Comment or Answer puts it into the user's prompt for them to finish (`"On the idea crdt (CRDTs for notes): "`);
  the others are sent at once (`"submit": true`). A card moved to another lane gets that lane's.

  | Lane | Its buttons |
  |---|---|
  | `ideas` | Comment, Expand (its section in the appendix), Go with it (to `decided`), Drop (to `parked`) |
  | `questions` | Answer, Suggest one (your answer, on its card and in your reply, until they agree) |
  | `decided` | Comment, Reopen (back to `questions`, or `ideas`) |
  | `risks` | Comment, Mitigate ("How would we mitigate the risk ID (TITLE)?") |
  | `parked` | Bring back (to `ideas`) |

- Your reply carries the conversation, as ever, and says in a line what the board gained ("On the board: 2 ideas, the
  conflicts question settled"), not the cards again.

## Its appendix

The detail a card has no room for goes in the appendix, under everything else: how a thing would work, why one option
over another, figures, commands, the options weighed. As long as it needs: bullets, `code`, a table inside.

- A section is a `markdown` in the `appendix` panel: its id `a1`, `a2`... in the order written, its title `A1 · CRDTs
  for notes` (✦ before it when this turn added or changed it, as on a card). Never renumbered: links point to it.
- **A card links to its sections**: its `markdown` ends with `[→ A1](LINK#a1)`, LINK your board's, the `link` that
  `show` replies with (`agent-ui://canvas/...`) without its `#...`. Clicking it puts the cursor on the section. A card
  can point to several sections, a section serve several cards.
- Write one as soon as the talk goes into the detail of something (how it would work, what it costs, why), and keep
  it current as the talk goes on (an `update` of its `markdown`), rather than lengthening the card. Expand (an idea's
  button) writes its section, or adds to it.
- A section stays while a card points to it; one that no card needs any more goes.

```sh
agent-ui update --canvas board crdt '{"markdown":"Merge with no server round trip. [→ A1](agent-ui://canvas/Claude%20%2F%20board#a1)"}'
agent-ui show --canvas board '{"id":"appendix","type":"panel","title":"📎 Appendix","dividers":true,"children":[{"id":"a1","type":"markdown","title":"✦ A1 · CRDTs for notes","markdown":"- Each phone keeps every note as a CRDT document (Automerge): edits merge in any order, with no server round trip.\n- Sync sends the changes the other side lacks, not the whole note.\n- The cost: a history that grows; compact it once every device has it."}]}'
agent-ui append --canvas board appendix '{"children":[{"id":"a2","type":"markdown","title":"✦ A2 · An outbox","markdown":"- ..."}]}'
```

## Each turn

Update it before you reply, the turn's changes in one `batch`: cards added (`append` to a lane's `children`), changed
(`update` one by its id), moved or dropped (`remove`, then `append` to its new lane), the appendix's sections written
or changed, last turn's ✦ taken off (cards and sections), the `head`'s figures. Then save it (below), in the same
command.

```sh
agent-ui update --canvas board crdt '{"title":"CRDTs for notes"}'
agent-ui append --canvas board decided '{"children":[{"id":"lastwrite","type":"markdown","title":"✦ The last write wins","markdown":"A field at a time, its history kept to undo it.","actions":[{"label":"Comment","prompt":"On the decision lastwrite (The last write wins): "},{"label":"Reopen","prompt":"Reopen the decision lastwrite (The last write wins).","submit":true}]}]}'
agent-ui append --canvas board ideas '{"children":[{"id":"deltas","type":"markdown","title":"✦ Send deltas","markdown":"Changes, not whole notes: less on a bad network.","actions":[{"label":"Comment","prompt":"On the idea deltas (Send deltas): "},{"label":"Expand","prompt":"Expand the idea deltas (Send deltas).","submit":true},{"label":"Go with it","prompt":"Go with the idea deltas (Send deltas).","submit":true},{"label":"Drop","prompt":"Drop the idea deltas (Send deltas).","submit":true}]}]}'
```

The same as one `batch`, with the question that was answered removed:

```sh
agent-ui batch --canvas board <<'EOF'
[{"op": "update", "id": "outbox", "title": "An outbox"},
 {"op": "update", "id": "scope", "title": "Notes only, first"},
 {"op": "remove", "id": "conflicts"},
 {"op": "update", "id": "head", "figures": [{"label": "Ideas", "value": 3, "change": "+1", "face": "warning"},
                                            {"label": "Open questions", "value": 0, "change": "-1", "face": "accent"},
                                            {"label": "Decided", "value": 2, "change": "+1", "face": "success"}]}]
EOF
```

A new component goes at the end of the canvas. One added under the lanes (a table, a diagram, `next` itself) once
`next` or `appendix` is there: they go back after it, removed and shown again as `get` has them, in the same batch
(`$new`, the turn's operations):

```sh
agent-ui get --canvas board \
  | jq --argjson new '[{"op":"show","id":"options","type":"table","title":"Options","columns":["Option","Cost"],"rows":[["CRDTs","a history to compact"]]}]' \
       '[.components[] | select(.id == "next" or .id == "appendix")] as $end
        | [$end[] | {op: "remove", id}] + $new + [$end[] | {op: "show"} + .]' \
  | agent-ui batch --canvas board
```

## Kept in a file

The canvas comes back with your session; to outlive it (another session, another agent, another day), save the board
in the project, a file per topic, after each turn's update: its components as `get` has them (a panel's cards
inside it, not again after it), each to show again:

```sh
mkdir -p .agent-ui/boards && agent-ui get --canvas board \
  | jq '[.components[].children? // empty | .. | objects | .id] as $kids
        | [.components[] | select(.id as $id | $kids | index($id) | not) | {op: "show"} + .]' \
  > .agent-ui/boards/offline-sync.json
```

To go on with a topic, or when a brainstorm starts on one already there (`ls .agent-ui/boards`): show it again, rather
than start anew, and say so.

```sh
agent-ui batch --canvas board < .agent-ui/boards/offline-sync.json
```

Its cards' links name the canvas they were made in (another session's, maybe): point them at yours, with the `link`
that batch replied with, and show it again.

```sh
link=$(agent-ui batch --canvas board < .agent-ui/boards/offline-sync.json | jq -r '.results[0].link | sub("#.*"; "")')
sed "s|agent-ui://canvas/[^#\"]*#|$link#|g" .agent-ui/boards/offline-sync.json | agent-ui batch --canvas board
```

## Talking about a card

A card comes to you by its buttons (above), or the user sends you the card itself, or a section ("Agent UI component
crdt (markdown), as it's shown: ..."): take it up (expand it, challenge it, weigh it against the others), and the
board follows what comes of it.

## When it's settled

The user says so, or picks it from the `head`'s actions: turn the board into what it was for. A write-up (the
decisions with their reasons, the questions left, the next steps; the appendix its body) where the project keeps its
docs; the next steps as issues in its tracker, if it has one. Leave the board shown, `next`'s steps ticked as they're
done; a new topic gets a board of its own (`agent-ui clear --canvas board`, after saving this one).
