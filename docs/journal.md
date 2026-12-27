# The journal

Design note, as built, 2026-11-21. One machine-wide SQLite file holds
every ledger, its history and the viewer's sign-in state; `bin/ledger`
(Ruby, Sequel) is the one command, reached as `ledger` on PATH, and no
command writes a file beside the journal. `show` prints a ledger as
Markdown; that text is the command's own output, free to change.

Codes in the schema and the text: U1 the event log, U2 derived states, U3
sequential ids, U4 versioned JSON, U5 the resume view, U7 no task tools,
U10 briefs, U11 `verified_by`, U12 the claim, U14 stalled, U16 criteria
per piece (the upgrades taken from a survey of tracker tools, section
10); S1 pictures as blobs, S2 the stall budget.

Where this note says *decision*, the choice was the orchestrator's or
the user's and is recorded in the goal's ledger; one marked reviewable
may be revisited. The code is the authority: where the two disagree,
this note is the stale one.

The file: `~/.local/state/orchestration/journal.db`, mode 0600 in a
directory made 0700 (it holds sesam's password hashes); `LEDGER_JOURNAL`
names another file (tests, a sandbox). *Decision*: the variable's name.
WAL mode, `foreign_keys = ON`, `busy_timeout = 10000`, every write a
`BEGIN IMMEDIATE` transaction. SQLite is 3.53.4 here (measured
2026-11-20, `sqlite3 -version`): `RETURNING`, partial indexes, `CHECK`
and `STRICT` are all available.

## 1. Schema

Two migration sets in one file: sesam's own (`Sesam.migrate(db)`,
version table `sesam_schema`, run first, as sesam asks, and only by
`Journal.open(accounts: true)`, which is the viewer's and the user
tasks': every other command leaves sesam unloaded, a load of about
0.25 s measured 2026-12-25) and the journal's (`Sequel::Migrator`, version table `ledger_schema`,
`lib/ledger/migrations/`). No journal table references sesam's; an
event names a viewer user as text, so deleting a user deletes no
history.

**Order is row order.** Items of one kind are shown in `id` order, which
is insertion order. No `position`
column, except inside lists on one line (links, choices, items, words).

**Ids.** An item's visible id is its kind letter and `n` (`P7`), unique
per ledger; references between items are foreign keys on row ids, so a
renumber changes one `n` and every structured reference follows. A
decision's id is `X<n>` (Links and view): given by the counter, shown by
`show ADDRESS X<n>`, the JSON and the viewer, never printed in the
Markdown. A Goal block's id is `G<n>`: given by the counter (`new`
gives `G1`, each `goal` revision the next), printed in its label
(`Goal G2 (2026-11-21, revised, verbatim):`) and taken by `goal PATH
G<n> --done | --undone` and `show PATH G<n>`. An `Out of scope,
noticed` line has the id `Z<n>` of its row, printed nowhere in the
Markdown. An ask of the user's (`asks`, migration 032) is `U<n>`, given
by the counter, shown as `  - U3 title — state` under the item it sits
under in `show` (its open ones), and by `show PATH U<n>` and the JSON.

**The tree.** Every item (a goal `G`, piece `P`, question `O`, ask `U`,
noticed line `Z`) is a thread of the work, and carries its place in it
(migration 033): `tree`, one row per item keyed by its kind and the id
of its row (`item_kind`, `item_id`; a noticed line's `Z<n>` is the id
of its row, so it keys as it is named, and a renumber, which changes
`n` only, leaves every key as it was), holding its `next_step`, its
`return_point` (where to come back to), `touched_at` (ms, the last
write of the item or of a row hanging from it, set by the write path
itself, so no command can forget it) and `trigger` (a piece's: the text of one trigger, below). The row is
made by the item's first write. The parent is a `links` row of kind
`parent`, from a goal, piece, question or noticed line to a goal,
piece or question, one at most per item; an ask's parent stays the item
it sits under (`asks.under_kind`, `asks.under_id`, set by `user-ask
--under`). The states are not stored: they are derived from the items'
own status (the threads page, README). An ask is *live* while it is
asked and not answered (the session's turn), *waiting* once answered
and not read (the only ask state that waits on the user), *done* once
read or acted on, *dropped* when superseded. An item with no parent edge
stays under a goal on the page.

**Ledger relations.** A ledger may be a subproject of another: one
primary parent, a live ledger and optionally one of its goals, plus
related links to other ledgers (migration 035, `ledger_relations`). A
second ledger for the user's work is either unrelated or a subproject,
and the session asks which; one parent, not a graph, keeps the index a
tree, and related links carry the rest; triggers may name another
ledger. A row belongs to the ledger that set it, so its event, its
snapshot and its undo carry it, and a related link is read from either
end. What the rows cannot say is derived at each read
(`Ledger::Relations`, on the Derive): whether the parent is closed now,
the goal's title and whether it is done, the ledgers under this one. The
rules that depend on other rows are the command's, not CHECKs: the parent
is a live ledger, it is not below this ledger (a loop), its goal is not
done. A parent that closes later is not refused anything: `check` says
`parent-closed`. Purging a ledger deletes the rows that point at it
(`other_id` cascades) and leaves a parent link whose goal was purged
pointing at the ledger alone (`goal_id` set NULL).

**A criterion's goal.** A criterion is tied to a goal of its ledger
(migration 036, `criteria.goal_id`, a Goal block's row, NULL for none):
the goal it was written under, so that a goal's figures (how many of its
criteria are met) can be drawn from the store. `criterion PATH new
--text T` ties the new one to the latest goal not done (`--goal G<n>`
names another; NULL when every goal is done), `criterion PATH D<n> --goal
G<n>` changes it, and the ledger's first criterion is tied to its first
goal. `show` and the JSON export say `goal` (`G<n>` or null); `check`
says `criterion-goal-done`, a warning that never fails, for a criterion
not met (unmarked, or marked not met) whose goal is done. The migration
tied each criterion that existed to the goal that was the latest when its
own event wrote it (the newest goal of its ledger first written at or
before it, from the events' times), and left NULL a criterion no event
carries or one written before every goal. Deleting a goal (purge) leaves
the criterion tied to none (`on_delete: :set_null`).

**The trigger.** A parked piece carries one trigger, from a closed list,
in `tree.trigger` as text (no migration: the column 033 reserved holds
it): `state P<n> STATE` or `state O<n> answered`, either of another
ledger as `state LEDGER:P<n> STATE`, `ledger LEDGER closed`, `peer
SESSION`, `session PLACE`, `commit`, `date YYYY-MM-DD`. Whether it fired is never
stored and never written by a hook: `Ledger::Triggers.read` derives it
at each read from the journal, after the event that wrote the text (so
arming again starts over). `state`: a change of that piece's status (or
of that question's `closed_at`) in the events, those of the other ledger
when it names one (event ids are the journal's, so "after the arming"
holds across ledgers); `ledger`: the other ledger's `closed_at`, set
after the arming; `commit`: an inserted
`piece_commits` row of this ledger; `peer`: an event whose actor is
`session:SESSION`, a peer's message being the write it makes here (the
journal holds no other); `session`: a row of `sessions` in PLACE or below
it, other than the session that armed the trigger, whose `at` is later
(a session's row is kept up as it writes, so it is a session seen
there, not only one opening); `date`: local midnight of the day. It
fires only while the piece is `deferred`; *picked* is the piece leaving
`deferred` after the fire; *folded* a fire more than a day old that was not
picked. A trigger that is the user's own word is no trigger: such a thread
waits on the user (`--awaits`). LEDGER is an address or `L<id>`; the
write resolves it and keeps `L<id>` in the text (an address can be taken
by another ledger later), and refuses a ledger that does not exist, a
closed one (the trigger would never fire), this one for `ledger`, and a
piece or question the other ledger lacks. The status line lists the fired, unpicked,
unfolded ones (`1 trigger fired: P7`). The outcome rows
`triggers.armed` (the arming command), `.fired`, `.picked` and `.folded`
(the first command to read each stage, once for each arming: its detail is
the text and `armed TIME`) are the instrumentation of the design's
section 10; the viewer and a dry run write none.

**The thread rules.** The design's T5 and T7 as four warning rules
(`unopened-untouched`, `side-goals`, `thread-untouched`, `duplicate-goal`;
`Ledger::ThreadFlags`, section 5), derived at each read from the `tree`
rows and the clock and never stored, as a trigger's state is. The choices
behind them:

- *They never fail, `--final` included.* A flag asks the user to split,
  drop or close, a decision the session cannot make; failing `--final` on
  it would hold the finish of a ledger whose work is done for a tidying
  nobody asked for at that moment. They are the notes of a warning rule
  (as `pictures-options`), so they appear on every check and the write
  path never compares them.
- *A side goal is a Goal block under another goal*, by the `parent` edge
  (`goal PATH G<n> --parent G<m>`), counted while it is not done: a later
  block with no parent is a revision of the same goal (section 1, Goal),
  never a second goal, so counting blocks would flag every ledger whose
  request was reworded. More than three (`SIDE_GOALS`) flags the goal.
- *Unopened is the page's word:* a live noticed line or a planned piece,
  untouched for 14 days (`UNOPENED_MS`) by `tree.touched_at`, which every
  item has since migration 033. *Live under* a thread is a direct child
  by the `parent` edge that is a goal not done, a piece not verified, kept,
  dropped or obsolete, an open question or a live noticed line; the
  thread itself is flagged at 7 days (`STALE_MS`), of any state. An item
  with no parent edge only stands under a goal for the page, so it is
  no child here.
- *Duplicates read the journal beside the ledger:* the live ledgers at
  the same `place`, each by its latest Goal block under no other goal,
  matched on title or on quote after lower-casing and setting every run
  of non-letters aside. `Derive.read` brings them (`twins`), as it brings
  the triggers; a Derive made from a Snapshot alone has none and raises no
  duplicate. A closed ledger raises no flag and is no twin.
- *The thresholds are in the flag's rule, the words are not:* the text of
  a flag names a count only where the data does (`4 side goals`), so the
  threads page's data does not change with the clock between two reads of
  an unchanged ledger. The status line's clause, `N flagged: IDS`, counts
  items, not flags.
- *Recorded once for each item, rule and local day:* `threads.flagged`
  (ref the item, detail `RULE DAY`), by the commands that print the status
  line, through `ThreadFlags::Recorder`; a `G` or `Z` ref is kept in the
  detail (`ref G1; RULE DAY`), the column taking `P` and `O` only. Not by a
  dry run, nor by the viewer or a hook.

**Lines that end.** A fact or a noticed line is live until it is done or
retired (migration 023: on `facts` and `noticed`, `until_piece_id` and
`until_kind`, `done_event_id`, `retired_event_id`, `retired_why`).
`--until P<n>:commit` (a commit recorded on that piece, `piece P<n>
--commits`) or `--until P<n>:verified` (that piece set verified) names
the event by the piece's row, so `renumber` follows; the same write
that records the event sets `done_event_id` to its own event's id on
every live line waiting for it. `retire PATH F<n>|Z<n> --why WORDS`
sets `retired_event_id` and `retired_why`. A noticed line the user
keeps stays live: `edit PATH Z<n> --keep WHY` sets `kept_why`
(migration 037), and the Markdown, the JSON (`noticed_items`) and the
page show the mark `[kept: WHY]`; a kept line is still retired or
opened later. All three are ordinary row
changes of their event: `undo` and `restore` take them back. A done or
retired line leaves `show`, `status`, the check rules (a code in its
text is not read), `brief`, `close`'s and `new --carry`'s noticed lines
and the JSON the viewer reads (`Snapshot#live_facts`, `live_noticed`,
`lib/ledger/expiry.rb`); it stays in the history, in `show --all` (its
line followed by `[done E<n>]` or `[retired E<n>: WHY]`), in `show PATH
F<n>` and in the JSON `refs`; a decision or piece that cites a retired
fact keeps its link.

**Questions keep their row.** `answer` and `ask --replaces` set
`questions.closed_at` instead of deleting the row (*decision*): a link
`X<n>` answers `O<n>` needs its target, and the graph page walks from a
piece back through the question to the user's words. `show` prints
under Open the rows whose `closed_at` is NULL; every derived state and
check reads those alone.

**Text classes.** `V` columns hold the user's words verbatim; `P`
columns hold the session's prose as given. Neither is ever reparsed:
whatever a check or a hook needs from a line is split out into its own
column by the writer once, when the row is written.

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/001_journal.rb (sketch: names, types, keys)
Sequel.migration do
    change do
        create_table(:ledgers) do
            primary_key :id
            String :place, null: false   # absolute dir the address names
            String :name, null: false, default: ""  # "" or "x" (LEDGER-x)
            String :project, null: false # project_name(), self-routed
            Bignum :created_at, null: false          # ms since the epoch
            Bignum :closed_at
            String :beat_line            # the stall counter: the last status line
            Integer :beat_count, null: false, default: 0
            index %i[place name], unique: true, where: { closed_at: nil }
        end
        create_table(:counters) do       # U3: the last n given, per kind
            foreign_key :ledger_id, :ledgers, null: false
            String :kind, null: false    # P O D C F N X
            Integer :last, null: false, default: 0
            primary_key %i[ledger_id kind]
        end
        create_table(:events) do         # U1: the write path
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Bignum :at, null: false
            String :actor, null: false   # session:<id> | cli | viewer:<user>
            String :command, null: false # piece, ask, take, undo, inbox, …
            String :argv, null: false    # JSON array, as given
            String :summary              # the line the command printed
            foreign_key :undoes, :events # undo: the event; restore: the target
            index %i[ledger_id id]
        end
        create_table(:event_rows) do     # what one event changed
            foreign_key :event_id, :events, null: false
            String :tbl, null: false
            Integer :row_id, null: false
            String :before               # JSON row; nil: inserted
            String :after                # JSON row; nil: deleted
            index %i[tbl row_id]
        end
        create_table(:goals) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :stamp, null: false   # P, inside the label's "(…)", no parentheses
            String :date, null: false    # YYYY-MM-DD, from the stamp
            TrueClass :revised, null: false
            String :title                # P; NULL or non-empty
            String :short                # P; NULL or non-empty
            String :context              # P; NULL or non-empty
            String :quote, null: false   # V; lines without "> ", non-empty
        end
        create_table(:criteria) do       # Done when
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false
            String :mark, null: false    # " " | "x" | "-"
            String :text, null: false    # P
            String :evidence             # P; "" = an empty "— evidence:"
            String :why                  # P
            foreign_key :goal_id, :goals, on_delete: :set_null # 036
            unique %i[ledger_id n]
        end
        create_table(:constraints) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false
            String :text, null: false    # V: the line after "C<n>: "
            String :quote, null: false   # V: the words a brief must carry
            unique %i[ledger_id n]
        end
        create_table(:facts) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false
            String :text, null: false    # P
            String :pointer, null: false # P, non-empty
            unique %i[ledger_id n]
        end
        create_table(:decisions) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false      # X<n>, not printed in the Markdown
            String :date, null: false
            String :body, null: false    # V when by user (quotes the user)
            String :by, null: false      # "user" | "me"
            String :note                 # P, the "(…)" after by
            String :subject              # "O3" when the body opens "O3:"
            unique %i[ledger_id n]
        end
        create_table(:links) do          # Links and view: X and O edges
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :kind, null: false    # answers replaces rests_on led_to parent
            String :from_kind, null: false   # X | O; parent: G P O Z
            Integer :from_row, null: false   # row id in that kind's table
            String :to_kind, null: false     # O X F C P; parent: G P O
            Integer :to_row, null: false     # row id in that kind's table
            foreign_key :event_id, :events, null: false
            index %i[ledger_id from_kind from_row]
            index %i[ledger_id to_kind to_row]
        end
        create_table(:pieces) do
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false
            String :status, null: false  # U2: the seven stored states
            String :kept_reason          # P, non-empty iff kept
            String :model                # haiku sonnet opus fable
            String :effort               # low medium high xhigh max
            String :skills               # "c, ruby"
            String :peer                 # peer: SESSION
            TrueClass :dash, null: false # an unrouted line wrote "— "
            String :title, null: false   # P
            String :detail               # P
            String :done_when            # P; NULL or non-empty
            String :evidence             # P
            String :problem              # P
            String :risk                 # P, "7/10 — …" as written
            Integer :risk_rating         # 0..10, split out at write
            String :plan                 # P
            String :after_tail           # P, prose after the after: ids
            String :for_tail             # P, prose after the for: ids
            String :verified_by          # U11: "me", a route, peer: X
            String :claimed_by           # U12: session id while out
            unique %i[ledger_id n]
            index %i[ledger_id status]
        end
        create_table(:piece_links) do    # — after: / — for:
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            String :kind, null: false    # "after" | "for"
            Integer :position, null: false
            foreign_key :after_id, :pieces
            foreign_key :criterion_id, :criteria
        end
        create_table(:piece_awaits) do   # — awaits: one row per word
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            Integer :position, null: false
            String :word, null: false    # start commit deploy push merge other
            String :what                 # P, other's "(…)"
        end
        create_table(:piece_scopes) do   # — scope: WORD = what | …
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            Integer :position, null: false
            String :word, null: false
            String :text, null: false    # P
        end
        create_table(:piece_briefs) do   # U10: no command writes it yet
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            Integer :version, null: false
            String :text, null: false    # P, the brief as sent
            foreign_key :event_id, :events, null: false
        end
        create_table(:piece_criteria) do # U16: no command writes it yet
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            Integer :position, null: false
            String :text, null: false    # P
            String :mark, null: false    # " " | "x" | "-"
            String :evidence             # P
        end
        create_table(:questions) do      # Open
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false
            String :title, null: false   # P
            String :detail, null: false  # P, the question sentence
            String :problem              # P
            String :risk                 # P, as written
            Integer :risk_rating
            String :recommend            # P
            String :recommend_was        # the recommend `ask O<n> --recommend` replaced
            String :recommend_reason     # its --reason; NULL while it never moved
            foreign_key :by_id, :pieces  # — by: P<n>
            String :no_picture           # P, --no-picture's why (not shown)
            String :tail                 # P, prose after a link's ids
            Bignum :closed_at            # NULL while under Open
            unique %i[ledger_id n]
            index %i[ledger_id closed_at]
        end
        create_table(:question_choices) do
            primary_key :id
            foreign_key :question_id, :questions, null: false
            Integer :position, null: false
            String :label, null: false   # P
            String :effect               # P
            String :cost                 # P
        end
        create_table(:question_items) do # — items: a | b
            primary_key :id
            foreign_key :question_id, :questions, null: false
            Integer :position, null: false
            String :text, null: false    # P
        end
        create_table(:question_sees) do  # — see: F2, C3
            primary_key :id
            foreign_key :question_id, :questions, null: false
            Integer :position, null: false
            foreign_key :constraint_id, :constraints
            foreign_key :criterion_id, :criteria
            foreign_key :fact_id, :facts
            foreign_key :piece_id, :pieces
        end
        create_table(:pictures) do       # S1: a mockup's files, as blobs
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :name, null: false    # the mockup's name (`mockup: NAME`)
            String :path, null: false    # "" for one file; else its path in the directory
            String :type, null: false    # the served content type (MOCKUP_TYPES)
            File :bytes, null: false     # the file, byte for byte (019 moves them)
            foreign_key :event_id, :events, null: false   # the mockup command
            unique %i[ledger_id name path]
        end
        create_table(:question_pictures) do  # — mockup: NAME | pending (P<n>)
            primary_key :id
            foreign_key :question_id, :questions, null: false
            Integer :position, null: false
            String :name                 # a pictures.name of this ledger
            foreign_key :pending_id, :pieces
        end
        create_table(:noticed) do        # Out of scope, noticed
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :line, null: false    # P, the whole line verbatim
            String :kept_why             # 037: the user kept it; P, non-empty
        end
        create_table(:asks) do           # U<n>: what the user asked (032)
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false      # U<n>
            String :title, null: false   # P, in the user's words
            String :quote, null: false   # V, the message it came from
            String :under_kind           # P, O or G; NULL: under no item
            Integer :under_id            # the row id in that item's table
            String :state, null: false, default: "asked"
                                         # asked answered read superseded acted-on
            String :answer               # V; set with answered_at
            Bignum :asked_at, null: false   # ms; so are the next three
            Bignum :answered_at
            Bignum :read_at
            Bignum :acted_at
            String :read_by              # page (a read entry) or word
            foreign_key :superseded_by, :asks   # set exactly when superseded
            foreign_key :repeat_of, :asks       # the earlier ask `--new` repeats
            unique %i[ledger_id n]
        end
        create_table(:tree) do           # the tree fields of an item (033)
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :item_kind, null: false   # G P O U Z
            Integer :item_id, null: false    # the row id in that kind's table
            String :next_step                # P; NULL or non-empty
            String :return_point             # P; NULL or non-empty
            String :trigger                  # P; a trigger's text, NULL for none
            Bignum :touched_at, null: false  # ms, the item's last write
            unique %i[ledger_id item_kind item_id]
        end
        create_table(:series_words) do   # the user's series words (034)
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            foreign_key :event_id, :events, null: false  # the filing event;
                                         # the rows of one series share it
            Integer :position, null: false   # as the user named the pieces
            foreign_key :piece_id, :pieces, null: false
            String :words, null: false   # commit, push or commit,push
            String :quote, null: false   # V, the user's message
            foreign_key :decision_id, :decisions  # set when consumed
            Bignum :dropped_at           # ms; a close dropped it pending
            unique %i[event_id piece_id]
        end
        create_table(:grants) do         # the user's standing grant (038)
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false, unique: true
            String :actions, null: false # commit, push, merge, in that order
            String :until_date           # YYYY-MM-DD, its last day; NULL: no end
            foreign_key :event_id, :events, null: false  # the `allow` event
        end                              # a revoke deletes the row
        create_table(:ledger_relations) do # how ledgers sit to each other (035)
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false  # the ledger that set it
            String :kind, null: false    # parent | related
            foreign_key :other_id, :ledgers, null: false, on_delete: :cascade
            foreign_key :goal_id, :goals, on_delete: :set_null  # parent only
            unique %i[ledger_id kind other_id]
            # unique index on (ledger_id) where kind = 'parent': one parent
        end
        create_table(:inbox_entries) do  # what the viewer sends
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            Integer :n, null: false      # N<n>, a malformed line's too
            String :at, null: false      # the viewer's "YYYY-MM-DD HH:MM:SS"
            String :ref                  # O3, P4, U3, "order", "close", "abandon", NULL: not a key
                                         # (a note, a tree action)
            String :payload, null: false # V: the JSON object as written:
                                         # ref, text, and choice, notes, picks,
                                         # word, order, replaces, comment or
                                         # picture (any, text, svg,
                                         # screenshot, page: on O<n> or P<n>),
                                         # read: true on a U<n>,
                                         # action and item (re-parent, park,
                                         # merge, not-a-thread, open-here,
                                         # done-and-back, supersede, open,
                                         # keep, acted-on, revoke) with
                                         # parent, trigger, into or by
            TrueClass :malformed, null: false, default: false
            foreign_key :taken_id, :events   # the take event
            unique %i[ledger_id n]
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/002_piece_returns.rb (sketch)
Sequel.migration do
    change do
        create_table(:piece_returns) do  # piece --status planned --cause
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            foreign_key :piece_id, :pieces, null: false
            foreign_key :event_id, :events, null: false # the return's write
            String :from_status, null: false # out | back
            String :cause, null: false   # brief split depth contract env
            index %i[ledger_id piece_id]
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/003_piece_pictures.rb (sketch)
Sequel.migration do
    change do
        create_table(:piece_pictures) do # mockup --piece P<n> --before|--after
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            Integer :position, null: false
            String :role, null: false    # before | after
            String :name, null: false    # a pictures.name of this ledger
            index :piece_id
        end
        alter_table(:pieces) do
            add_column :no_picture, String # P, --no-picture's why
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/005_waker.rb (sketch)
Sequel.migration do
    change do
        create_table(:sessions) do       # session-start, per session
            String :session_id, primary_key: true
            String :socket               # CLAUDE_CODE_MESSAGING_SOCKET
            String :cwd, null: false     # where claude --resume runs
            Bignum :at, null: false
        end
        create_table(:session_ledgers) do # its directory's ledgers
            foreign_key :session_id, :sessions, type: String,
                                                on_update: :cascade
            foreign_key :ledger_id, :ledgers, null: false
            primary_key %i[session_id ledger_id]
        end
        create_table(:session_stops) do  # stamp: the last turn end
            String :session_id, primary_key: true
            Bignum :at, null: false
        end
        alter_table(:ledgers) do         # waker PATH on|off
            add_column :waker, TrueClass, null: false, default: false
        end
        create_table(:wakes) do          # every wake, as it went
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            String :session_id, null: false
            Bignum :at, null: false
            String :path, null: false    # socket | resume
            String :outcome, null: false # posted, resumed, copied ID, failed: …
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/006_goal_done.rb (sketch)
Sequel.migration do
    up do
        # goals built again, its rows copied, n given in id order per
        # ledger (SQLite adds a NOT NULL column or a CHECK only by copy)
        create_table(:goals) do
            # ... the columns of 001, and:
            Integer :n, null: false      # G<n>
            Bignum :done_at              # ms; NULL while the goal is active
            String :done_evidence        # P; set exactly while done
            unique %i[ledger_id n]
        end
        # counters: G joins the kinds, each ledger's at its blocks
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/008_picture_pending.rb (sketch)
Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :picture_pending, String # P, NULL or non-empty
            add_column :picture_holds, String   # P, NULL or non-empty
            add_column :picture_holds_at, Integer # ms, set with holds
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/009_choice_pictures.rb (sketch)
Sequel.migration do
    change do
        alter_table(:question_choices) do
            add_column :picture, String  # a pictures.name of this ledger
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/010_piece_assessments.rb (sketch)
Sequel.migration do
    change do
        create_table(:piece_assessments) do # piece --announce FILE
            primary_key :id
            foreign_key :ledger_id, :ledgers, null: false
            foreign_key :piece_id, :pieces, null: false
            foreign_key :event_id, :events, null: false # the write
            String :session              # who dispatched, when known
            String :what, null: false    # WHAT
            String :why, null: false     # WHY, raw
            String :model, null: false   # WHICH: the model named
            String :effort               # WHICH: effort, when given
            String :axis                 # WHICH: highest axis, lower-cased
            String :axis_level           # low | mid | high
            Integer :risk_rating         # RISK: N of N/10, NULL unrated
            String :risk_text, null: false # RISK, whole
            String :mode, null: false    # MODE, raw
            TrueClass :mode_attended, null: false # MODE's first word
            String :block, null: false   # the block as read
            index %i[ledger_id piece_id]
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/011_no_commit.rb (sketch)
Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :no_commit, String # P, NULL or non-empty
        end
    end
end
```

**A piece's before/after.** A piece awaiting a word that changes
something the user sees shows it: `mockup PATH FILE --piece P<n>
--before|--after` stores one file as a `pictures` row and a
`piece_pictures` row naming it as that side (position 0 before, 1
after); `piece P<n> --no-picture WHY` stores in `pieces.no_picture` why
it needs none. Both go through the write path, so `undo` and `restore`
take a side or a reason back; the blobs stay, as for a question (S1).
`piece P<n> --picture-pending WHY` stores in `pieces.picture_pending`
(migration 008) why the picture is being redrawn; the next `mockup
--piece P<n>` sets it back to NULL in its own write, as does an empty
WHY. `piece P<n> --picture-holds WHY` stores the why in
`pieces.picture_holds` and the write's time in `pieces.picture_holds_at`
(both migration 008, cleared together by an empty WHY): pictures-fresh
measures from the later of that time and the last picture.
`piece P<n>` refuses a `--scope`, `--problem` or `--plan` whose value
differs from a non-empty stored one while the user's word on the piece is
pending (an untaken `inbox_entries` row with `ref` P<n> whose payload has a
`word`) or given (a `led_to` link to the piece written by a `word` event,
not undone, later than the newest `piece_awaits` insert for it); the same
value, a first fill and every other flag are allowed, and a write whose
`--awaits` is non-empty and differs from the stored ones lifts it
(`Commands::PieceWordScope`).
`piece P<n> --hold WHY` stores in `pieces.hold` (migration 020) why a
planned piece is held back on purpose; an empty WHY, or any status but
`planned`, sets it back to NULL in the same write. The piece's line
says `— held: WHY` and the status line `held: P22 (WHY)` in place of
`ready, unsent`; a hold that names pieces counts as cleared once each
has settled (section 3).
`piece P<n> --context TEXT` stores in `pieces.context` (migration 026) the
plain words on where the piece sits, what is seen today and why it is
wanted; an empty TEXT clears it to NULL. Nothing else writes it, and a
piece written before the migration holds NULL. The piece's line says `—
context: TEXT` first among its fields, right after the title, and the
JSON `context`; the card draws it as its first paragraph.
`piece P<n> --doing STEP` stores in `pieces.doing` (migration 024) the
step the session itself is working a piece at (merging, staging,
gating it); it is allowed on a piece that is `out`, `back`, or `verified`
and holding no commit, and refused on any other (planned, blocked,
deferred, kept, dropped, obsolete, a verified piece already committed). An
empty STEP clears it; any change of status, and commits landing on a
verified piece, set it back to NULL in the same write, unless the write
gives a STEP. The piece's line says `— doing:
STEP`, the status line `doing: P22 (STEP)` and the JSON `doing`. A
delegate's step is not written by the delegate: the hooks see it
(`delegate-seen`, section 7) and keep it in `delegates/SESSION_ID`
beside the journal, outside the ledger's history; the viewer draws the
running icon of a piece from the two (`Render::Running`). When a
picture was placed, and what a field held then, are read
from `event_rows` (`Ledger::Stamps`, carried by the Snapshot beside its
rows): a picture row's last write, and the after of the field's row's
last write by that time (a question's choices, the rows alive then).

**An option's picture.** `mockup PATH FILE --question O<n> --choice
LABEL` stores one picture as a `pictures` row and names it in the
option's `question_choices.picture` (migration 009), one per option:
a second is refused without `--replace`, which swaps the name (the
old blob stays). The label is matched folded, as `choice --drop` does;
an unknown one is refused with the question's labels. The picture goes
with its row when the option is dropped. The write path records it, so
`undo` takes it back. `show` and the Markdown line print
`— picture: NAME` after the option, the JSON choice carries `picture`
when set; pictures-fresh reads only the question's own pictures.

**A goal's done mark.** Every Goal block is live until it is marked
done: a ledger that takes each new request as a revised block keeps
the earlier ones in action. `goal PATH G<n> --done EVIDENCE` sets
`done_at` (the event's time) and `done_evidence` in one write; `--undone`
clears both. The write path records it, so `undo` and `restore` take
it back. The Markdown adds `Done: EVIDENCE` under the block's In short;
the viewer shows the active blocks and folds the done ones.

**The waker's tables** (section 8) sit outside the write path: a
session, its stops and its wakes are no ledger's items, so no event
records them and `undo` does not reach them; the switch,
`ledgers.waker`, is a ledger's column and goes through it (the `waker`
event). `session_stops` keeps the last stop of a session alone. The
messaging token is stored nowhere.

**A piece's returns.** A piece out or back that goes back to planned
(a retry) says why: `piece P<n> --status planned --cause C` writes a
`piece_returns` row in the same event as the status, its time and actor
those of the event. The causes: `brief`, the brief lacked something;
`split`, the piece was cut wrong; `depth`, the tier or the effort was too
low; `contract`, the delegate broke the escalation contract; `env`, the
environment failed. The row goes through the write path, so `undo` and
`restore` take it back with the status.

**A dispatch's assessment.** `piece P<n> --announce FILE` reads the
ANNOUNCE block the delegation skill's hook hands it (`-`: stdin) and
writes one `piece_assessments` row (migration 010) per call, its time
and actor those of the event, `session` from `--session` or
`CLAUDE_CODE_SESSION_ID` when known. The block is the line `ANNOUNCE`
then `LABEL: text` lines, each of WHAT, WHY, WHICH, RISK and MODE once,
up to the first blank line (`lib/ledger/text/announce.rb`): `what`,
`why` (raw); from WHICH, `MODEL[, effort: E] — highest axis: AXIS
(low|mid|high)`, `model`, `effort` and `axis` (lower-cased) with
`axis_level`, an effort or an axis left out NULL; from RISK,
`risk_text` whole and `risk_rating` the N of an opening `N/10 — `
(the delegation scripts' RATED), NULL without one; `mode` raw and
`mode_attended` from its first word, attended or unattended; `block`
as read. A block without the ANNOUNCE line, without a label or with
one twice, with a line of another shape, a WHICH of another shape or a
MODE opening with another word is refused, nothing written. Identical
blocks on one piece are rows of their own (a fan-out), and `undo`
takes one back.

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/004_deferred.rb (sketch)
Sequel.migration do
    no_transaction                   # Sequel turns the foreign keys off
    up do
        alter_table(:pieces) { add_column :until, String } # P
        alter_table(:pieces) do      # the table rebuilt, every CHECK given
            add_constraint :pieces_status, "status IN (…, 'deferred')"
            # … the other CHECKs of 001, as they were
        end
    end
end
```

**A deferred piece.** A piece not done that waits on an event to come,
not on the user (`Judge the practices after three closures`), is
`deferred`, the event in `pieces.until`: `piece P<n> --status deferred
--until CONDITION`. Any later status clears `until`. SQLite changes a
`CHECK` only by rebuilding the table: 004 lets Sequel's `alter_table`
rebuild `pieces` (columns, the unique `(ledger_id, n)`, the index and
the foreign keys carried over) and gives every `CHECK` again, since
the rebuild keeps only those it is given. It runs outside a migration
transaction, so that Sequel can turn the foreign keys off and the
tables naming `pieces` keep naming it.

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/012_builds_obsolete.rb (sketch)
Sequel.migration do
    no_transaction                   # as 004: the table is rebuilt
    up do
        alter_table(:pieces) do
            add_foreign_key :builds_id, :questions   # P --builds O<n>
            add_foreign_key :obsoleted_by_id, :pieces # P --obsoleted-by
        end
        alter_table(:pieces) do      # the status CHECK gains 'obsolete'
            # … every CHECK of 001 and 004 given again, and
            add_constraint :pieces_obsolete,
                           "(status = 'obsolete') = (obsoleted_by_id IS NOT NULL)"
        end
        add_index :pieces, :builds_id, unique: true # apart from the rebuild
    end
end
```

**A piece that builds questions, a piece made obsolete.** Migration
012 added `pieces.builds_id`; migration 028 moves the link to
`questions.built_by_id` (the piece that builds the question, `piece P<n>
--builds O<n>[,O<m>...]`, `none` clears them), so one piece builds
several questions and a question still has one builder at most; each
must be open when the link is set, and a list replaces what the piece
built. 028 rebuilds `pieces` less the column (SQLite refuses to drop a
column a foreign key names), outside a transaction with the foreign keys
off, and rewrites the events written before (`builds_id` out of the
pieces' rows, `built_by_id` null into the questions') so `undo` still
matches them. While one of them
is open, `word P<n> --word start` on the piece is refused (`answer O<n>
first`), and the viewer draws the piece on each open question's card,
the one button sending the answer then the start only on the last open
one (section 6). It adds
`pieces.obsoleted_by_id` (a piece) and the status `obsolete`, set only
together: `piece P<n> --status obsolete --obsoleted-by P<m>`, refused
when P<m> is obsolete or dropped or P<n> itself, or when P<n> is out.
An obsolete piece awaits no word (its awaits and scope rows go) and,
like a dropped one, is terminal: out of the live counts, an `after` it
ends, a piece still waiting for it refused by `pieces-order`, and not
unfinished for `--final`; `stats` counts it neither as blocked nor as a
return. Any other status clears `obsoleted_by_id`. The status `CHECK`
changes as in 004: the table is rebuilt with every `CHECK` given again,
the unique index added after the rebuild.

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/013_piece_commits.rb (sketch)
Sequel.migration do
    change do
        create_table(:piece_commits) do # piece --commits SHA[,SHA...]
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            Integer :position, null: false
            String :sha, null: false     # 7-40 lower-case hex
            unique %i[piece_id sha]
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/014_irreversible.rb (sketch)
Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :irreversible, TrueClass, null: false, default: false
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/022_piece_diffs.rb (sketch)
Sequel.migration do
    change do
        create_table(:piece_diffs) do # piece --diff, piece --awaits commit
            primary_key :id
            foreign_key :piece_id, :pieces, null: false, unique: true
            foreign_key :event_id, :events, null: false # the last capture
            String :tree, null: false # git write-tree of the index
            String :repo, null: false # the stamps file's name (GateStamp)
            String :diff, null: false # the text, whole or cut at 512 KiB
            Integer :size, null: false # bytes of the whole diff
        end
    end
end
```

Migration 025 adds `place` (the checkout's top directory) and `branch`
(its checked-out branch, NULL when detached) to it, both NULL on rows
captured before.

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/015_gates_report.rb (sketch)
Sequel.migration do
    change do
        create_table(:piece_gates) do # piece --gate "NAME: STATE (DETAIL)"
            primary_key :id
            foreign_key :piece_id, :pieces, null: false
            foreign_key :event_id, :events, null: false # the last write
            String :name, null: false    # unique per piece
            String :state, null: false   # queued running passed failed
            String :detail               # NULL or non-empty
            unique %i[piece_id name]
        end
        create_table(:piece_reports) do # piece --report FILE
            primary_key :id
            foreign_key :piece_id, :pieces, null: false, unique: true
            foreign_key :event_id, :events, null: false # the last write
            String :status, null: false  # the first line
            String :body                 # up to 12 lines after it, or NULL
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/016_said_in.rb (sketch)
Sequel.migration do
    change do
        alter_table(:goals) do
            add_column :said_in, String  # P, --said-in WHERE; NULL or non-empty
        end
        alter_table(:constraints) do
            add_column :said_in, String  # P, --said-in WHERE; NULL or non-empty
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/017_event_rows_event_id.rb (sketch)
Sequel.migration do
    up do
        # the ledger's joins search event_rows by event, not scan it;
        # IF NOT EXISTS, so a journal that holds the index migrates
        run "CREATE INDEX IF NOT EXISTS event_rows_event_id_index " \
            "ON event_rows (event_id)"
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/018_beat_session.rb (sketch)
Sequel.migration do
    change do
        alter_table(:ledgers) do
            add_column :beat_session, String # the session whose check last beat
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/026_piece_context.rb (sketch)
Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :context, String  # P, NULL or non-empty
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/027_drop_assumptions.rb (sketch)
# The assumptions practice removed (HISTORY.md): the tables 007 made go,
# with the event rows that changed them and each ledger's A counter.
Sequel.migration do
    up do
        # event_rows where tbl is assumptions, assumption_sees or
        # assumption_links: deleted
        # drop_table: assumption_sees, assumption_links, assumptions
        # counters where kind = 'A': deleted; counters_kind CHECK is
        # back to P O D C F N X G (links never held an assumption)
    end
end
```

```ruby
# lib/ledger/migrations/032_asks.rb (sketch)
# The user's asks: the table, and U joins the counted kinds, each
# ledger's counter at zero. The counters' CHECK is dropped and added
# again, as 006 and 027 did; `down` deletes the asks' event rows and the
# U counters, drops the table and puts the CHECK back to P O D C F N X G.
Sequel.migration do
    up do
        # create_table(:asks), its CHECKs as the table below says
        # alter_table(:counters): counters_kind gains 'U'
        # INSERT INTO counters SELECT id, 'U', 0 FROM ledgers
    end
end
```

```ruby
# lib/ledger/migrations/033_tree.rb (sketch)
# The tree fields and the parent edge: the table; the links CHECK gains
# `parent` (a goal, piece, question or noticed line under a goal, piece
# or question), dropped and added again as 006 and 027 did, and a unique
# index so that an item has one parent; every item that exists gets a row,
# its time that of its last event (else its ledger's creation). `down`
# deletes the tree's event rows and the parent links, drops the index, puts
# the CHECK back and drops the table.
Sequel.migration do
    up do
        # create_table(:tree), its CHECKs as the table below says
        # alter_table(:links): links_ends gains the parent edge
        # add_index :links, ledger_id from_kind from_row, unique, where kind = 'parent'
        # INSERT INTO tree SELECT ... FROM goals, pieces, questions, asks, noticed
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/024_piece_doing.rb (sketch)
Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :doing, String    # P, NULL or non-empty
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/020_piece_hold.rb (sketch)
Sequel.migration do
    change do
        alter_table(:pieces) do
            add_column :hold, String     # P, NULL or non-empty
        end
    end
end
```

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/023_expiry.rb (sketch)
Sequel.migration do
    change do
        %i[facts noticed].each do |table|
            alter_table(table) do
                add_foreign_key :until_piece_id, :pieces # NULL: no expiry
                add_column :until_kind, String # commit | verified
                add_foreign_key :done_event_id, :events # the event reached
                add_foreign_key :retired_event_id, :events # `retire`
                add_column :retired_why, String # non-empty with it
            end
        end
    end
end
```

The `CHECK` constraints the migrations add, each one a check rule the
schema makes impossible (section 5):

| Table | Constraint |
|---|---|
| goals | `quote <> ''`; `stamp` without a leading `(`; `title`, `short`, `context` NULL or `<> ''`; `done_at` and `done_evidence` both NULL or both set, `done_evidence <> ''`; `n` unique per ledger |
| criteria | `mark IN (' ','x','-')`; not both `evidence` and `why` |
| facts | `pointer <> ''` |
| decisions | `by IN ('user','me')`; `date` matches `____-__-__` |
| pieces | `status IN (planned,out,back,verified,blocked,dropped,kept,deferred,obsolete)` (012) |
| pieces | `status = 'obsolete'` exactly when `obsoleted_by_id` is set (012) |
| pieces | kept: `kept_reason <> ''` and no route; else `model`+`effort` or `peer` |
| pieces | `model`, `effort` in their lists; `done_when` NULL or `<> ''` |
| pieces | `status <> 'verified'` or `evidence <> ''` and `verified_by` set |
| pieces | `risk_rating BETWEEN 0 AND 10`; `claimed_by` set exactly while out |
| piece_links | after: `after_id` set and `<> piece_id`; for: `criterion_id` set |
| piece_awaits | `word` in the list; `what <> ''` iff other |
| piece_criteria | `mark IN (' ','x','-')` |
| piece_returns | `from_status IN ('out','back')`; `cause IN ('brief','split','depth','contract','env')` |
| piece_commits | `sha` 7 to 40 lower-case hex digits, unique per piece (013) |
| piece_gates | `state IN ('queued','running','passed','failed')`; `name <> ''`, unique per piece; `detail` NULL or non-empty (015) |
| piece_reports | `status <> ''`; one per piece (015) |
| piece_diffs | `tree` hex, 40 characters or more; `diff <> ''`; `size > 0`; one per piece (022) |
| piece_assessments | `axis_level` NULL or `IN ('low','mid','high')`; `risk_rating` NULL or `BETWEEN 0 AND 10` |
| piece_pictures | `role IN ('before','after')` |
| questions | `risk_rating BETWEEN 0 AND 10` |
| question_sees, question_pictures | exactly one target column set |
| pictures | `name <> ''`; `type` in the served list |
| picture_blobs | `sha256` 64 lower-case hex digits (019) |
| links | `kind` and its ends: answers X→O; replaces X→X or O→O; rests_on X→F or C; led_to X→P or O; parent G, P, O or Z→G, P or O (033); `to_row` set; one `parent` per item (a unique index, 033) |
| tree | `item_kind IN ('G','P','O','U','Z')`; `next_step` and `return_point` NULL or non-empty; one row per ledger, kind and item (033) |
| counters | `kind IN ('P','O','D','C','F','N','X','G','U')` (032) |
| series_words | `words IN ('commit','push','commit,push')`, `quote <> ''`, one row per piece in a series (034) |
| grants | `actions` one of the seven non-empty subsets of `commit`, `push`, `merge`, listed in that order; `until_date` NULL or `YYYY-MM-DD`; one row per ledger (038) |
| ledger_relations | `kind IN ('parent','related')`; `other_id <> ledger_id`; `goal_id` only on a parent link; one row per ledger, kind and other ledger, and one `parent` per ledger (a unique index) (035) |
| asks | `title <> ''`, `quote <> ''`; `state IN ('asked','answered','read','superseded','acted-on')`; `under_kind` and `under_id` both set or both NULL, the kind P, O or G; `answer` and `answered_at` both set or both NULL, an answer non-empty; `read_at` and `read_by` both set or both NULL, `read_by` `page` or `word`; `state = 'superseded'` exactly when `superseded_by` is set; one `n` per ledger (032) |
| wakes | `path IN ('socket','resume')` |
| outcomes | `kind IN ('refusal','flag_on','flag_off','hook','practice','threads')` (031); `ref` NULL or `P<n>`/`O<n>` (021) |

A `pictures.name` is unique per ledger with its `path`; a mockup placed
as a directory is one `name` with a row per file, `path` the file's
place under it, the page the viewer opens being the one `mockup`'s
picking rule names. A `question_pictures.name` or a
`piece_pictures.name` is checked by the
writer against `pictures` of the same ledger (a foreign key cannot name
a non-unique column). `links.to_row` is a row id in the table
`to_kind` names (`X` decisions, `O` questions, `F` facts, `C`
constraints, `P` pieces); SQLite cannot key one column to five tables,
so the rule `links` (section 5) proves the target exists, and the
writer resolves it inside the transaction.

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/019_picture_blobs.rb (sketch)
Sequel.migration do
    up do
        create_table(:picture_blobs) do  # S1: each distinct file once
            String :sha256, primary_key: true # lower-case hex of the bytes
            File :bytes, null: false     # the file, byte for byte
            Integer :size, null: false   # length(bytes)
        end
        create_table(:pictures_moved) do # pictures, built again beside it
            # ... the columns of 001's pictures but `bytes`, and:
            foreign_key :sha256, :picture_blobs, type: String, null: false
        end
        # each row copied with its bytes stored as a blob once, then
        # pictures dropped, pictures_moved renamed, an index on sha256
    end
end
```

**A picture's bytes are stored once** (migration 019): `picture_blobs`
holds each distinct file under the SHA-256 of its bytes, and a
`pictures` row points to one by `sha256`. A writer stores the blob
when the journal does not hold that content yet and points to it
(`Pictures.blob`); a reader joins through the pointer. A file placed
again, by `--replace`, a redraw or another ledger, adds a row and no
bytes. Migration 019 moved the rows already there, one blob per
distinct content, and dropped `pictures.bytes`, by rebuilding the table
in the migration's one transaction; the file keeps the freed pages
(about twice its size) until a `VACUUM`.

```ruby
# frozen_string_literal: true

# lib/ledger/migrations/021_outcomes.rb (sketch)
Sequel.migration do
    change do
        create_table(:outcomes) do       # not events: undo never reaches them
            primary_key :id
            foreign_key :ledger_id, :ledgers # NULL when none is known
            String :session              # NULL outside a session
            Integer :at, null: false     # ms since the epoch
            String :kind, null: false    # refusal flag_on flag_off hook
            String :rule, null: false    # check, hook or flag name
            String :ref                  # P<n> or O<n>, NULL when about no item
            String :detail               # the refusal's words, a verdict's why
            index %i[ledger_id kind]
        end
    end
end
```

**What the practice did is counted** (migration 021): `outcomes` holds
one row per outcome, `ledger_id` (NULL when none is known), `session`
(`CLAUDE_CODE_SESSION_ID`, NULL outside a session), `at` (ms), `kind`,
`rule`, `ref` and `detail`. `refusal`: a writer word's refusal (the
words that write: `new`, `goal`, `fact`, `constraint`,
`decide`, `noticed`, `criterion`, `edit`, `retire`, `piece`, `ask`, `answer`,
`word`, `choice`, `renumber`, `undo`, `restore`, `take`, `mockup`,
`close`, `purge`, `vacuum`, `waker`, `prune-pictures`; a read word's refusal is not
recorded), one row per rule a write made worse (`FAIL rule`), else
under the refusal's own rule: `second-ledger` (`new` beside a live
ledger without `--confirmed`), `word-gate` (a word with no message of
the user's since it was asked), `usage`, `unknown`, `claimed`,
`locked`, `constraint` (a row the schema refused), `refused` for the
rest; `final`, one per FAIL line, for a `close` the finish gate refused
(exit 1); none for `purge` without `--confirmed`, a preview; its ledger the live one at the first word naming an address, its
`ref` the first word naming a piece or question, its `detail` the
refusal's words. A PreToolUse hook's deny is a `refusal` too, `rule`
the hook's name, `detail` its reason. `flag_on`, `flag_off`: written by
`check` without `--peek` when a piece's flag (`unsent`, `stalled`,
`pictures-fresh`, a piece being redrawn not stale) or an open
question's `pictures-fresh` (`ref` `O<n>`) differs from the last row
for that item and flag (none: off). `hook`: a Stop hook's verdict
(`finish`, `status-stop`, `inbox`, `uncommitted`, `ask-capture`), `detail`
`sent-back: WHY` or `let-through: WHY` (retry, work not over, final
passes, deferred-only, nothing in flight, status unchanged, status
shown, nothing pending, nothing uncommitted, already named), written
only when a live ledger sits at the payload's places: a sent-back every
time, a let-through only when its detail differs from that hook's last
row for the same session and ledger, so a quiet session writes nothing
per turn. A hook's ledger is the one live ledger at those places (none
when several), its session the payload's `session_id`, else
`CLAUDE_CODE_SESSION_ID`. `practice` (migration 029, which makes
the table again under the wider `kind` list and keeps its rows): a
practice done that nothing above records, two rules, so that a
judgment can count them. `close-summary`: written by `close` after
the write, one row for the ledger closed when its after-action block
names an item (`detail` `N lines`, the item lines under the heading);
none for the empty block, a refused close or a dry run. `status-label`: written by the
`heartbeat` hook when it shows a `Status (TITLE) — …` line, `detail`
the title, only when a live ledger sits at the payload's places and the
title differs from the last one recorded for the session and ledger
(`changed`, as a let-through), so a quiet session writes none per
turn; a line with no title is not shown, so not recorded.
`threads` (migration 031, which makes the table again under the wider
`kind` list and keeps its rows): an event of a mechanism of the threads
design (its section 10), one row each, `rule` named `MECHANISM.EVENT`
(`asks.read-page`, `triggers.picked`, `freshness.stale-shown`,
`words.series-consumed`), `ref`
the `P<n>` or `O<n>` it concerns (any other ref goes to `detail` as
`ref X`, the column's check being unchanged), `detail` free text, the
ledger and session as for the other kinds. The mechanisms and their
events are one list, `Ledger::ThreadsEvents::MECHANISMS`
(`lib/ledger/threads_events.rb`), which `ThreadsEvents.record` checks:
an unknown event is refused with a line and not written. Per mechanism
the list marks the events that mean its output was acted on: threads,
a resume (`resumed-return-point`, `resumed-trigger`, `resumed-by-hand`);
asks, a read or an act (`read-page`, `read-word`, `acted-on`; `unfiled-held`, the `ask-capture` hook holding a stop, and `marked-not-ask`, `user-ask --not-an-ask`, are cost, section 7); return
points, `taken`; triggers, `picked`; page, `mark-made`; freshness,
`write-after-stale`; words (the series words of section 4 and the carried words), `series-consumed`, `carried`; replies (whose events include `taken-meanwhile`,
`inbox --follow` naming the actor that took a held entry, `code-untitled`, one per code the `titled-codes` hook refused, ref the code, detail its title, and `code-false-positive`, the refusal `code-false-positive` marks as wrong; `viewer-down`, a probe of the health URL that found the viewer down, detail its reason; `detail-inline`, `viewer-status --detail-inline` marking a reply as carrying its detail in the text, detail the same reason: section 3) and polls none
(their events are cost, the fewer the better). One event of the design has no row: the `polls` split `remains-typed`/`status-typed` (the `ask-capture` hook reads a poll as one sentence kind and records `polls.typed`, whose count the report's polls measure uses). Written so far: `threads.wrong-session-matched` by `match` (a message that looks like a thread of another place, W4 of the threads design), `triggers.armed`, `.fired`, `.picked`, `.folded` (The trigger, section 1), `threads.flagged` by the commands that print the status line (The thread rules, section 1), `asks.*` by `user-ask`, `threads.opened` and `threads.re-parented` by the item commands that give or change a parent (`--parent`, section 4), `threads.merged` by `merge` and `threads.not-a-thread` by `not-a-thread` (section 4), `return-points.shown` by the threads page, which posts `return-point-shown` when a card shows a return point (ref the thread; detail its kind, as for `page.card-opened`). `threads-report` (section 4) counts them. The life of a thread is written by the write path itself, after the write commits and outside any transaction of the caller (`Ledger::ThreadsLife`, from the rows before and after it; none for a dry run): `threads.parked` (a piece entered `deferred`; detail `until TEXT`), `threads.resumed-trigger` (it left `deferred` with its trigger picked by that very write), `threads.resumed-return-point` (it left it and the same write took its return point, below) and `threads.resumed-by-hand` (any other leaving, for a live status; detail `now STATUS`; a piece going from `deferred` to dropped or obsolete is dropped, not resumed), `threads.done` (a piece verified or kept, ref and detail the status; a goal done, a question closed) and `threads.dropped` (a piece dropped or obsolete). A return point is the `return_point` of an item with a child under it (`Ledger::ReturnPoints`); a child has ended when it is a piece verified, kept, dropped or obsolete, a question closed, a goal done or an ask read, acted on or superseded, at the `touched_at` of its `tree` row. `return-points.taken`: the item is written by a write that leaves its return point unchanged, after a child ended since the item was last written (ref the item, detail `after P7`, the latest child); `return-points.ignored`: a write finds such a child ended a day or more ago and the item still unwritten since, written once for each item and child (a ledger nobody writes is never swept, so its ignored points are counted when it is next written; a later take still counts as taken). `page.mark-made` is the viewer's: the `Sender` writes it for each "Mark read" send after the inbox transaction commits (ref the ask, folded into the detail as `ref U1; read`). `page.ledger-seen` is the user's mark that a ledger has been seen, posted by the viewer to `/l/ID/seen` (the page's token, no other field): one row with no ref and no detail, its `session` the viewer's actor (`viewer:USER`) and its `at` the time of the mark; it is no ledger item and no event, so it moves no `updated_at` and cannot be undone, and `Ledger::LedgerSeen` reads the newest one back per ledger (`seen_at` in the export). `replies.waiting-lines-shown` is written when `status`, `check`, `survey` or the Stop status line shows a ledger whose line names what waits on the user (the clauses `waiting on you`, `being prepared`, `your word`; detail the clauses as shown), only when the detail differs from the last such row of the session and ledger, so a quiet session writes none per turn (`Ledger::WaitingShown`). The two
`freshness` rows are `Ledger::Freshness`'s (section 3): `stale-shown`,
`detail` `since ISO-TIME` (the stale-since time), written when `status`,
`check` or the Stop status line first shows a ledger stale, once per
stale-since time for the session and ledger; `write-after-stale`, written
by the write path (`Write`) after a write commits on a ledger whose last
`stale-shown` row is newer than its previous event, to the journal the
writer holds.
The rows are
written by `Ledger::Outcomes` (`lib/ledger/outcomes.rb`) in their own
short transaction, after a refused write rolled back, to the journal the
writing command holds (its `path:`, never one re-derived from
`LEDGER_JOURNAL`; a hook, holding none, takes the one its environment
names); the recorder
never raises: a failure is one line on stderr for a command, nothing
for a hook (whose answer must not change), and no journal file means
nothing written. Under the bundle it writes through Sequel; a fast-path
hook through the `sqlite3` program, as `stamp` does. The rows are not
events: `undo` and `restore` never touch them; `purge` deletes a
purged ledger's.

**A picture is in use while a row names it** (`prune-pictures`,
`lib/ledger/prune_pictures.rb`): a `piece_pictures` row (before or
after), a `question_pictures` row or a `question_choices.picture` of the
same ledger, whatever the state of the piece or question, since
`Read` lists all of them. `pictures` rows are not in `event_rows`, so a
`--replace` or an `undo` of a `mockup` removes the naming row and leaves
the picture row: that row, named by nothing, is the one an `undo` or
`restore` could name again, and the only kind pruned. It goes when the
event that placed it is older than the age given; the contents no
remaining picture points to go with it. A restore that names a pruned
picture reinstates the naming row, the name then has no `pictures` row.

**A ledger's address** is the path its file had:
`PLACE/LEDGER.md` or `PLACE/LEDGER-NAME.md`, resolved against the
current directory and never touched on disk. Every command
takes it as its `PATH`. A live ledger is unique by
`(place, name)`; a closed one keeps its row with `closed_at` set, so a
new ledger can take the address. The viewer's URL id is
`sha1(address)[0, 10]`.

## 2. The write path

Every command that changes a ledger runs inside one call:

```ruby
Ledger::Write.run(journal, address, command, argv, own:, dry:) do |change|
    pid = change.next_id("P")          # U3, inside the transaction
    change.insert(:pieces, n: pid, ...) # every row change goes through
    change.update(:pieces, row, status: "out", claimed_by: session)
end
```

1. `BEGIN IMMEDIATE`: the write lock is taken before anything is read,
   so two writers never read the same state.
   A writer still waiting after 10 s is refused, exit 2, "journal is
   locked by another writer".
2. Read the ledger's *before* snapshot (`Ledger::Snapshot`, every row
   of the ledger, the shape every reader uses).
3. Insert the `events` row: time in ms, actor (`session:` +
   `CLAUDE_CODE_SESSION_ID` when set, else `cli`; `viewer:<user>` from
   the viewer), command, argv as JSON. **One event per
   command** (U1), whatever it touches: `answer --take` is one event
   whose rows include the inbox entries it took.
4. The block's changes go through `change`, which writes the row and
   an `event_rows` line with its JSON before and after.
5. `change.next_id(kind)` is `UPDATE counters SET last = last + 1 …
   RETURNING last` (U3): an id answered, dropped or undone is never
   given again, and two writers cannot take the same one.
6. Read the *after* snapshot and run the checks on both (section 5).
   The write is refused, and the transaction rolled back, when *after*
   fails a rule *before* passed or names `own` (the id written) in a
   failure: a write may not leave a ledger worse than it found it.
   `codes` is compared finer, as (item, code) pairs: a write is refused
   for it only when it adds a pair (`FAIL codes -- P3: W9`), so a status
   change or a reword that keeps or removes a code on an item already
   flagged passes; `check` and the status line still show every pair.
7. `--dry-run`: print the unified diff of `show` before and after
   (`--- ADDRESS`, `+++ ADDRESS (after)`), "dry run: nothing written",
   roll back. Exit 0, or 2 with the refusal it would give.
8. `COMMIT`; print what the command prints (section 4), the new id
   alone on the first line for `piece new`, `ask`, `fact`,
   `constraint`, `criterion new`, `renumber`, `decide`,
   `answer` and `word` (each files a decision, so each gives an
   `X<n>`), then the status line.

```text
┌──────────────────────────────────┐
│ BEGIN IMMEDIATE                  ├──► locked after 10 s: exit 2
└─────────────────┬────────────────┘
                  ▾
┌──────────────────────────────────┐
│ before snapshot                  │
└─────────────────┬────────────────┘
                  ▾
┌──────────────────────────────────┐
│ events row, one per command      │
└─────────────────┬────────────────┘
                  ▾
┌──────────────────────────────────┐
│ the block's insert, update       │  each also writes an event_rows line
└─────────────────┬────────────────┘
                  ▾
┌──────────────────────────────────┐
│ after snapshot, checks on both   ├──► worse: rollback, exit 2
└─────────────────┬────────────────┘
                  ▾
┌──────────────────────────────────┐
│ --dry-run ?                      ├──► yes: print the diff, rollback, exit 0
└─────────────────┬────────────────┘
                  ▾
┌──────────────────────────────────┐
│ COMMIT, print the result         │
└──────────────────────────────────┘
```

**The viewer as a writer.** The viewer's inbox entries and its takes go
through the same call, in-process, actor `viewer:<user>`, command
`inbox`; it is one more writer under the same lock, so a session and the
viewer at once, or two sessions, serialize on `BEGIN IMMEDIATE` and
neither reads a state the other is changing. The viewer's tray (batch
mode, README) is one such call: every item the user collected, checked
first and filed together, one `inbox` event with an `N<n>` per item; one
item refused and the call writes nothing. A tree action (`re-parent`,
`park`, `merge`, `not-a-thread`, `open-here`, `done-and-back`,
`supersede`, and on a noticed line `open` and `keep`, on an ask `acted-on`,
and `revoke`, which is about the ledger and names no item)
is one more entry of the same call: `action`, `item` and its
fields in the payload, `ref` NULL, checked against the ledger as it stands
(an item of another ledger is no item; a thread done or dropped, a loop
and a missing field are each a 409), never a write of the item.

**Withdraw: the one row the viewer removes.** `POST /l/ID/withdraw` (the
page's token, Origin and Host as every send; the field `entry`, `N<n>`)
calls `Ledger::InboxWithdraw`: one write, command `withdraw`, actor
`viewer:<user>`, summary `withdrew N<n>`, the `inbox_entries` row deleted
as an ordinary row change of its event; like `inbox` and `take` the event
is silent to `undo`, which passes over it, and `undo` and `restore` never
return an inbox row (`History::KEPT`). It is no
extra kind of entry, because a withdraw that a session must honour would
leave the user's words filed after they took them back; the row goes
instead, and the race is the lock's. The write opens `BEGIN IMMEDIATE`,
as every take does, then reads the entry: the viewer account that sent it
(the actor of the event that inserted the row) and no session having taken
it (`taken_id` NULL) are the two conditions, and the delete follows in the
same transaction. A take and a withdraw of one entry are therefore two
writes in a line, never interleaved: the first wins, and the second reads
what it did and is refused, with its reason. A withdraw after a take: `N5
is already taken by SESSION at TIME: it is filed` (409, the entry stays);
a take after a withdraw: `N5 was withdrawn by the user: there is nothing to
file` (no row is found, and a `withdraw` event whose summary names it is);
`ledger inbox --follow` names an entry it held and the user withdrew
meanwhile (`withdrawn meanwhile by the user`). Refused too: an entry sent
by another account, an unknown one, one withdrawn before. The number of a
withdrawn entry is never given again. *Decision*:
inside a request thread the viewer waits at most 2 s, not 10
(`busy_timeout` on its own connection), and answers 503, "the journal is
busy" and try again: a request thread held 10 s is the slow work
`sinatra-service` keeps out of requests.

**Links.** The commands that know an edge write it with the item:
`answer` writes `X<n>` answers `O<n>` and sets the question's
`closed_at`; `ask --replaces O<m>` writes `O<n>` replaces `O<m>` and the
decision it files; `piece … --by X<n>` writes `X<n>` led_to `P<n>`;
`decide --rests-on F2,C3 --led-to P4,O5` writes those edges. Every
target is resolved to its row inside the transaction and refused, exit
2, when it is not this ledger's.

**The claim (U12).** `piece P<n> --status out` stores the session id in
`claimed_by`; it needs one (`CLAUDE_CODE_SESSION_ID`, or `--session
ID`), and is refused without, exit 2. While a piece is `out` under one
session, `--status out` from another is refused, naming the holder and
the time of the event that claimed it. Any status other than `out`
clears the claim; a session taking over a piece another left sets it
`planned`, then `out`. Other changes from another session pass: a
resumed orchestrator records `back` and `verified`.

**What is not an event.** The beat (`ledgers.beat_line`, `beat_count`,
`beat_session`, migration 018, written by `check` without `--peek`, and only by the
ledger's owner: `beat_session` when set, else the session of the actor
`session:<id>` of the ledger's first event; a check by another session,
or with no `CLAUDE_CODE_SESSION_ID`, prints the line and writes nothing,
as `--peek` does; a ledger with no owner counts every check) and the counters: neither is the
ledger's content, an undo must not move them, and a beat row would read
as activity to U14. *Decision.*

**Undo (U1).** The ledger's last event whose command changed its items
(not `take`, `inbox`, `withdraw`, `close`, nor `undo` itself) is reverted: every
`event_rows` line's *before* is written back, provided the row still
equals its *after*; inbox entries are never reverted (the user's
channel, and the takes, are never undone). The revert is itself an
event (`undo`, `undoes` = that event). One level: when the last such
event is an undo, "nothing to undo". A `pictures` row is never written
to `event_rows` and never reverted (a picture placed is kept, so an
undo or a restore can show it again): undoing a `mockup` event puts back the question's
`question_pictures` rows, or the piece's `piece_pictures` rows, alone;
the blobs stay, as the files on disk stayed (S1).

**Restore (U1).** `restore ADDRESS --to E<n>` reverts, in one
`restore` event, every item-changing event of the ledger after `E<n>`,
newest first, by the same rule. Without `--to` it lists the ledger's
last ten events (`E<n>  time  actor  command  summary`) and exits 2.

## 3. Derived states (U2, U14)

Stored: `planned`, `out`, `back`, `verified`, `blocked`, `dropped`,
`kept` (with its reason), `deferred` (with its `until`), `obsolete`
(with its `obsoleted_by`). Everything
below is computed per read from the snapshot and the events, never
stored.

```text
            claim         hand-back         verified-by
┌─────────┐        ┌─────┐          ┌──────┐          ┌──────────┐
│ planned │───────►│ out │─────────►│ back │─────────►│ verified │
└─────────┘        └──┬──┘          └──┬───┘          └──────────┘
     ▴                │                │
     └────────────────┴────────────────┘
        a return: --status planned, with --cause
```

The other statuses are reached by one flag each: `blocked`, `dropped`,
`kept` (`--status 'kept: REASON'`), `deferred` (`--until`) and `obsolete`
(`--obsoleted-by`, not from `out`). The figure names the edges a command
gates: `out` needs a session (section 2), a return to `planned` needs a
`--cause`, `verified` needs `--verified-by`.

| State | Rule |
|---|---|
| settled | `verified` or `kept` |
| unfinished | `planned`, `out`, `back` or `deferred` (`--final` fails on these) |
| in flight | `blocked`, `back`, `out`, `planned`, `deferred`, in that urgency |
| ready | `planned`, no `piece_awaits` row, every `after` piece `verified`, `kept`, `dropped` or `obsolete` (a piece with no `after` is ready), and not held |
| held | `planned` with a `pieces.hold` (migration 020, set by `piece P<n> --hold WHY`); derived as released, with nothing written, when WHY names pieces (`P<n>`) and every one has settled in the ledger: `dropped` or `obsolete`, or `verified` or `kept` unless it awaits a commit or merge word and holds no commit yet (a WHY naming none is never released; `--hold` refuses a P<n> the ledger lacks; a `--hold` already released on write prints `hold released: P2 is verified`); `Ledger::Hold`. Any status but `planned` written by a command clears the column |
| ready since | the later of the last event row touching the piece and the event that last set each `after` piece `verified`, `kept`, `dropped` or `obsolete` |
| unsent | ready for longer than the ready limit: 120 minutes, `LEDGER_READY_LIMIT` (minutes) overrides (S2); the age is the time since it became ready |
| awaiting | its `piece_awaits` rows, in position order |
| stalled (U14) | `out`, and no event row touching it for more than the stall budget: 60 minutes, `LEDGER_STALL_MINUTES` overrides (S2) |
| question preparing | its `by` piece, unless that piece awaits the user's word (`held_by`), or a `pending` picture's piece is not settled |
| question answerable | not preparing |
| asked since (O<n>) | the later of the question's insert event and the event that last settled its preparer |
| asked since (P<n>:word) | the event that inserted that `piece_awaits` row |
| stuck (`unchanged ×N`) | the status line equals `beat_line`; `beat_count` is N |
| touched at | the time of the last event row touching the piece (the stall's clock; the viewer says `stalled 2 h`) |

"Touching it" means an `event_rows` line on the piece's row or on one of
its `piece_links`, `piece_awaits`, `piece_scopes`, `piece_briefs`,
`piece_criteria` rows.

**The stall budget (S2).** `Ledger::Derive::STALL_MINUTES = 60`, read
once at start from `LEDGER_STALL_MINUTES` when set; a value that is not
a whole number above 0 is refused, exit 2, at the first command that
derives (hard error over a silent default). The ready limit,
`Ledger::Ready::LIMIT = 120`, is read the same way from
`LEDGER_READY_LIMIT`, and a bad value is refused the same way, naming
the variable. An unsent piece is never a failing check: no rule reads
the clock, so a write is never refused (Worse) because time made a
piece unsent. A question with
`closed_at` set is in no derived state.

**The status line**, headed by its ledger: TITLE is the latest Goal
block's title as stored, the ledger's address when none is set, so
that two live ledgers in one session print lines told apart; a lone
ledger's line carries it too. Then, with `deferred:` (each piece with
its condition), then `stalled:`
(U14) after `blocked:`, then `ready, unsent:` (each unsent piece with
its age, `25 min`, `3 h` or `2 days`, as the viewer says a wait), then
`held:` (each held piece with its reason, `P22 (waits for P28)`):

```text
Status (TITLE) — criteria 3/4 · pieces 14/15 verified, 1 kept ·
out: P2 · back: … · blocked: … · deferred: P6 (three closures) ·
stalled: P2 · ready, unsent: P65 (2 days),
P70 (3 h) · waiting on you: O3 · being
prepared: O9 (P36) · your word: P47 (commit, deploy) · from the
viewer: N1 · done: propose close
```

on one line, `written HH:MM` (the ledger's newest event; the ISO date
before the time when it is not today) and `stale since HH:MM` ahead of
`done: propose close` on the lines `status` and `check` print and the
hooks show (`Derive::StatusLine` with `freshness:`; a write's closing
line has none). The ledger is stale when the session's activity, the
newest of its edit record's mtime and the `C` lines of its `delegates/`
file, is newer than the last write by more than
`Freshness::STALE_AFTER` (20 minutes); the viewer, with no session,
takes the sessions linked in `session_ledgers`. `· unchanged ×N` appended by `check` (not `--peek`) when it
repeats (a renamed goal changes the line, so the count restarts). The
readers key on the parts after the head: `status --json`'s
`propose_close` on the line's end, the viewer on its ` · ` parts, its
ledger page dropping the title (`Status — criteria …`), since the page
already names the ledger.

`viewer down` comes last, after the freshness clauses, on the lines
`status`, `check` and `survey` print and the Stop status line shows, when
the viewer does not answer its health URL (`Derive::StatusLine` with
`viewer_down:`; a write's closing line has none). Only the user starts the
viewer, so a reply whose detail lives on a page says so and carries the
detail inline when the mark is there (the design's W2). The health URL is
`$LEDGER_VIEWER_URL` as given (`off`: no probe, no mark, which the suites
set), else built from the viewer's settings read as it reads them: the
first `bind` address (a wildcard host named `localhost`), `https` when
`tls` is set, then `prefix` and `/health`. `Ledger::ViewerProbe.probe`
asks it once with a timeout of 1 s, connecting and reading together: up on
a 200 `ok`, down with a reason otherwise (`connection refused`, `no answer
within 1 s`, `answered CODE, not 200 ok`, or the system's words); a
certificate is not verified, only an answer is asked for. The line reads
the last probe from `viewer/probe` beside the journal, `MS`, `up` or
`down`, the URL and the reason, tab-separated and replaced whole through a
temporary name, while it is under `ViewerState::TTL` (30 s) old and of the
same URL, and probes anew otherwise, so a run of status lines is one
request; a probe that finds the viewer down is a `replies.viewer-down`
outcome of the ledger shown, not written inside a transaction of the
caller's nor by a dry run. The user's word that the viewer is up
(`viewer-status --up`, section 4) is the empty file `viewer/up/SESSION`:
it removes the mark and lets `--detail-inline` refuse, for that session
only; a file untouched for `ViewerState::STALE` (7 days) is not read and
is removed when another is written.

## 4. The command contract

`bin/ledger` is a POSIX sh launcher (section 7) that runs
`Ledger::CLI.run(ARGV)` (`lib/ledger/cli.rb`, OptionParser, one class
per command in `lib/ledger/commands/`). Exit status: 0 done, 1 a check
that fails (or a wait that timed out), 2 a refusal or a usage error,
nothing written. Every writer takes `--dry-run` but `new`, `take`,
`close`, `mockup`, `waker` and `purge`. "Checks" means the write path's step 6. A refusal
that comes from the schema (a CHECK, a unique key) is reported as the
command's refusal, exit 2, nothing written.

| Command | Output | Refusals (exit 2) |
|---|---|---|
| `new PATH --goal --title --short [--context] [--date] [--carry CLOSED] [--under LEDGER[:G<n>]] [--confirmed WORDS] [--said-in WHERE]` | the address, then the quote's warning (below); with `--under`, the new ledger's first event also writes its parent link (`under`, below); with `--confirmed`, the new ledger holds a Decision by user quoting the words and naming the live ledgers it sits beside | address live; another live ledger in the same directory or its `.claude/` without `--confirmed` (the refusal names them: a second ledger there is a fork the user confirms); `--confirmed` with no live ledger there; title fails the title rule; empty `--short`; `--carry` names no closed ledger (it takes an address, its newest close, or `L<id>`); `--under` refused as `under` refuses a parent (nothing is made) |
| `under PATH [LEDGER[:G<n>]\|none] [--related LEDGER]... [--unrelated LEDGER]... [--dry-run]` | `under: L<id> ADDRESS [G<n> "TITLE"] [(closed)]` and `related: L<id> ADDRESS, ...` lines (`not under or related to any ledger` for none), then the status line; one event (`under`, `ledger_relations` rows) that undo takes back. The parent is made or changed (one row, updated in place); `none` deletes it; each `--unrelated` deletes this ledger's own link and each `--related` makes one, in that order. LEDGER is the address of a live ledger or `L<id>`; a related link is symmetric (read from either end) and kept by the ledger that set it | nothing given; a ledger or goal that does not exist (`ledger-unknown`, `goal-unknown`); the ledger itself (`ledger-self`); a closed ledger (`ledger-closed`); a parent that sits under this ledger (`ledger-loop`); a parent goal that is done (`goal-done`); `none` with no parent; a related link already there, from either end; `--unrelated` of a ledger not related, or of a link the other ledger set (the refusal gives the command to run there) |
| `goal PATH --quote --title --short [--context] [--date] [--said-in WHERE] [--dry-run]` | the new Goal block (its id the next `G<n>`, a `Said in: WHERE` line before the quote with `--said-in`), status line; the quote's warning (below) | title; empty short; quote under 4 words (a go-ahead); `--done` or `--undone` without a `G<n>`; checks |
| `goal PATH G<n> (--done EVIDENCE \| --undone) [--dry-run]` | the Goal block, status line | not `G<n>`; no such block; neither or both of `--done`, `--undone`; empty evidence; `--done` on a block done, `--undone` on one active; with `--quote`, `--title`, `--short`, `--context`, `--date` or `--said-in`; checks |
| `check [--final] [--peek] [--fix-hints] [--json] PATH` | `ok  name` / `FAIL name -- detail` per rule, `  hint:` after a FAIL, status line (the beat, unless `--peek`); without `--peek`, the pieces' flags that moved recorded in `outcomes` (section 1); `--json` prints JSON v1 | exit 1 on any FAIL |
| `show PATH [ID] [--json [--since WHEN]] [--all]` | PATH a live address or `L<id>`, live or closed; no ID: the whole ledger as Markdown, a block of `under:` and `related:` lines under its header line when it has a parent or related ledgers (the lines `under` prints), each noticed line ending with its `(Z<n>)`, the facts and noticed lines done or retired left out unless `--all` keeps them, each followed by `[done E<n>]` or `[retired E<n>: WHY]`, a closed one's followed by a blank line and `closed: TIME` or `abandoned: TIME` (ISO 8601, `closed_at`); an ID (`P`, `O`, `D`, `C`, `F`, `A`, `X`, `G`, `U`, `Z`): its fields as `key: value` lines, links as `answers: O3`, `rests-on: F2, C3` lines, a piece's returns as `return: CAUSE, from STATUS, TIME` lines and its dispatches announced as `assessment: TIME, MODEL, effort: E, axis: AXIS (LEVEL), risk: N/10, attended` lines (what the block left out left out, `risk: unrated` without N/10), its gates as `gate: NAME STATE (DETAIL), TIME` lines and its report as `report: STATUS, TIME` followed by its lines, each indented two spaces; or JSON v1, with `--since WHEN` (a time, or `seen`) carrying `moved_since` (section 6); a fact done or retired is still asked for by its id (`until`, `done`, `retired`, `why` lines when it has them) | unknown id; `--all` with an ID or `--json`; `--since` without `--json` or with an ID; `--since seen` for a ledger never marked; `--since` not a time |
| `status PATH [--json]` | the status line; JSON v1 | |
| `brief PATH P<n>` | read-only, no beat, no event: one JSON object (pretty-printed, no `schema` key) holding what a brief for the piece is built from (`lib/ledger/piece_brief.rb`): `piece` `{id, title, what, done_when, route}` (`what` the detail, `route` as the piece line writes it, `kept: REASON` for a kept piece); `goals`, each Goal block not marked done, `{id, title, short, quote}`, the latest one alone when all are done; `constraints`, every one, `{id, quote, where}` (`where` nil when the line is not `"QUOTE" — WHERE`); `facts` `{id, text, pointer}`, those whose pointer names a path the piece's detail or plan names (the same path, or one under a directory the other names; paths found as `brief-constraints` finds them, `lib/ledger/text/paths.rb`) and those linked to it: a fact a decision that led to it rests on, one a question it builds or draws (`--by`) sees (`lib/ledger/piece_facts.rb`); `builds`, a list of `{question, decision, text}` for the questions it builds, `decision` and `text` the `X<n>` answering it and its body, both null while it is open; `answers`, the decisions by user with a `led_to` edge to it, `{id, date, text}` | not `P<n>`; no such piece; no live ledger |
| `survey [DIR] [--peer NAME] [--json]` | read-only, for a session with no goal: each live ledger at DIR (the current directory by default) or under it: its address, its status line as `check --peek` prints it, its pending entries as `inbox` prints them; with `--peer`, the pieces of any live ledger whose `peer` is exactly NAME, one `ADDRESS  piece line` each; nothing found says so; no beat, no event; JSON v1 | |
| `match PATH [TEXT...] [--json]` | read-only: whether a message typed in the session at PATH looks like a thread of another place (`lib/ledger/thread_match.rb`). TEXT is the message, else standard input. Its significant words (`lib/ledger/thread_words.rb`: folded to lower case without accents, plural `s` dropped, English and French stop words and words under three letters left out) are compared with the words of each live item of every live ledger: a goal, a piece not verified, kept, dropped or obsolete, an open question; an item's words are its title, its next step (the `tree` field, else a piece's doing line or plan) and the title of the goal above it. An item's score is the number of words it shares with the text. A thread of another place (a place other than PATH's) is named only when its score is at least 2, exceeds the best score of any item at PATH's place by at least 1, and no other place holds an item of the same score; it prints `this looks like PLACE's thread CODE (TITLE)` (PLACE the directory's last name), else nothing, exit 0. A line printed is one `threads.wrong-session-matched` outcome of PATH's ledger (ref the code when a P or O; detail the place, the thread and the scores, never the text); no ledger item, event or beat is written. `--json`: see below | no live ledger at PATH |
| `stats [PATH] [--json]` | one row per route over every ledger, live and closed, or one (a live address, or `L<id>` live or closed): `route` (`MODEL, effort: E`, `peer: NAME` or `kept`, the route a piece has now), `pieces`, `unsent` (the pieces of the live ledgers ready and unsent now), `returns` (by cause from `piece_returns`, a return in `event_rows` with no row as `unrecorded`); then, when a `piece_assessments` row exists, a blank line and a section `by assessment`: a table by highest axis (by name, `unstated` last) and one by model (haiku to fable, then others by name), each row `dispatches` (its rows), `pieces` (the pieces whose first dispatch it holds), `verified first` (of those, the ones verified with no return), `returns` (by cause, each return laid on the piece's last dispatch before it; one before any dispatch counts nowhere), in JSON `assessments: {by_axis: [{axis, dispatches, pieces, verified_first, returns}], by_model: [{model, …}]}`, `axis` null for unstated, always present; over every ledger (no PATH), a last line `closed ledgers: N finished, M abandoned` (an abandoned one: its `close` event's `argv` holds `--abandon`), in JSON `closed: {finished, abandoned}`; when an `outcomes` row exists, a blank line and a section `outcomes`: one row per kind and rule, `count` (over every ledger every row, those with no ledger included; over one, its rows) and `by ledger` (`L3 2, L5 1`), in JSON `outcomes: [{kind, rule, count, ledgers: {"L<id>": n}}]`; JSON v1. Only the events still in force count: no undo or restore, nor an event one of them reverted (unless a later restore reverted that revert). Reads `events`, `event_rows`, `piece_returns` and `piece_assessments`, writes nothing (no event, no beat, no outcome) | unknown address or `L<id>` |
| `threads-report [PATH] [--since DATE] [--baseline FILE] [--json]` | per mechanism of `ThreadsEvents::MECHANISMS`, over the `outcomes` rows of kind `threads` of the window (from DATE, YYYY-MM-DD local midnight; every row by default) of every ledger or one (a live address, or `L<id>`): `fired` (every event of the mechanism), `acted on` (the events its list marks, `-` for a mechanism with none), then, for a mechanism that targets a baseline measure (polls: `poll`, replies: `code`, freshness: `stale`, asks: `repeat`), the `baseline` rate per active hour from the row `all` of the baseline file (`--baseline FILE`, else the environment variable `LEDGER_THREADS_BASELINE`, else the column says `no baseline given`) and the `window` rate, `not measured yet` where it cannot be computed; only polls can: the user's messages that are only `remains?`, `status?` and the like, in the transcripts of the sessions that wrote a threads row in the window (`Ledger::Transcript`), per active hour (pauses over 30 minutes left out, the baseline's rule); a second table counts every `MECHANISM.EVENT`; JSON v1 `{kind: "threads-report", since, baseline, mechanisms: [{mechanism, fired, acted, events: {EVENT: n}, measure: {name, baseline, window} or null}]}`, `window` null when not measured. Reads only, writes nothing (no event, no beat, no outcome) | unknown address or `L<id>`; `--since` not a date; a `--baseline` file missing or holding no header and row `all` |
| `viewer-status PATH [--detail-inline \| --up --quote WORDS [--said-in WHERE]]` | asks the health URL now (section 3) and prints `viewer up` (exit 0), `viewer down (REASON)` (exit 1) or, with the probe off, `viewer unknown (the probe is off)` (exit 0); one `replies.viewer-down` outcome of the ledger (detail the reason, session the session's) for a viewer found down. `--detail-inline`: a down viewer also gives one `replies.detail-inline` outcome (same detail): the reply carries its detail in the text. `--up --quote WORDS`: files the user's word for the session (`viewer/up/SESSION`), printing `viewer up: the user's word, for this session`; the quote is looked for in the user's messages (`Heard#quoted!`: a warning when it is in none, unless `--said-in` says where); with the word filed, the command prints `viewer up (the user's word; the probe says down: REASON)` and exits 0. No ledger item, event or beat is written; it is a writer to the skill gate, as it writes outcome rows and the word's file | no live ledger at PATH; `--up` with `--detail-inline`; `--up` without `--quote`, with an empty or multi-line one, or with no session id; `--detail-inline` while the viewer is up, the user has said it is up, or the probe is off |
| `merge PATH CODE --into CODE [--take N<n>] [--dry-run]` | `merged: CODE into CODE`, then `moved: N under it, N asks, N waits and builds`, and the status line; one event (`merge`): the `parent` links to the merged item and the asks filed under it re-pointed at the target; a piece set `obsolete` with `obsoleted_by_id` the target (claim, hold, doing, kept reason and until cleared, its `piece_awaits` and `piece_scopes` deleted, the `after` links naming it re-pointed at the target or deleted when the waiter is the target or already waits after it, the questions it builds given to the target); a question closed (`closed_at`) by a new decision by me `O<n>: merged into O<m>` with its `answers` edge. Once the write is committed a `threads.merged` outcome (ref the merged item, detail `into CODE`; none for a dry run) | a code that is no `P<n>` or `O<n>` of this ledger (a merge never crosses ledgers); a piece and a question; the item into itself; the target a descendant of the item (`tree-loop`); the item verified, dropped, obsolete, kept or an answered question; a piece out; a target verified, dropped, obsolete or answered; no `--into`; `--take` of an entry that is no merge of CODE into that target, taken before or unknown (nothing is written) |
| `not-a-thread PATH CODE [--why WORDS] [--quote TEXT] [--said-in WHERE] [--take N<n>] [--dry-run]` | `not a thread: CODE (dropped\|retired)` and the status line; one event (`not-a-thread`): a planned, blocked or deferred piece dropped as `close --abandon` drops one (awaits and scope deleted), a noticed line retired as `retire` does (`retired_why` WHY, default `not a thread`); and a decision by me `CODE is not a thread[: WHY][. The user said: "QUOTE"]` (no subject). Once committed a `threads.not-a-thread` outcome (ref the piece, else `ref CODE` in the detail; detail WHY; none for a dry run). The quote is warned of, not refused, when no message of the user's in the session's transcript holds it | not a `P<n>` or `Z<n>` of this ledger, an ask `U<n>` included (it stays in the user's words: the refusal points to `user-ask PATH U<n> --by U<m>`, `--acted` and `user-ask PATH --not-an-ask QUOTE`); a piece out, back, verified, kept, dropped or obsolete; a noticed line already retired or done; a `--why` or `--quote` empty or holding a line break; `--take` of an entry that is no not-a-thread of CODE, taken before or unknown |
| `code-false-positive PATH CODE [WHY]` | `code-false-positive: CODE recorded`; one `replies.code-false-positive` outcome of the ledger (ref CODE when a P or O, else the detail begins `ref CODE`; detail WHY): the `titled-codes` hook (section 7) was wrong to refuse CODE. No ledger item, event or beat is written | no live ledger at PATH; an empty CODE; a CODE or WHY holding a line break |
| `close PATH [--abandon] [--take N<n>…]` | the after-action block, read from the ledger's events in the close's write and kept as its event's `summary`: `after action:`, then each of these lines that has an item: `returned: P2 (depth), P5 (unrecorded)` (every return, its cause from `piece_returns`, `unrecorded` without a row), `blocked: P4` (the pieces ever blocked), `stalled: P6 (2.5 h)` (the pieces with a span out over an hour, the longest), `answered: O1 12 min, O3 2.1 h` (each closed question, from the event inserting it to the event writing its `answers` edge; `O3 (no ask record)` or `O3 (no answer record)` when that event or edge is not found), `by me: X4` (the decisions by me); with none of these, the block is the one line `after action: nothing returned, blocked or stalled`; the returns, blocked pieces and spans are those `stats` counts, from the events still in force. Then `closed: ADDRESS (L<id>)`, then `noticed, to carry: N` and the lines; `--take` takes the entries (the viewer's Close, `ref` `close`, or its Abandon, `ref` `abandon`) in the close's event. `--abandon` closes it unfinished, `--final` not required: in the same event, every piece planned, out, back or blocked set `dropped` with its `piece_awaits` and `piece_scopes` rows deleted (as `word --word drop` does), every open question closed by a decision by user `O<n>: abandoned with the ledger` with its `answers` edge, then `closed_at`; the line is `abandoned: ADDRESS (L<id>)`. No column marks it: an abandoned ledger is a closed one whose `close` event's `argv` holds `--abandon` (`lib/ledger/abandon.rb`). A close is never undone: `undo` and `restore` take a live ledger | `--final` fails, unless `--abandon` (FAIL lines, exit 1), a refused close taking nothing; inbox pending besides the entries taken (with `--abandon` too: `not abandoned; an entry is pending`); an entry unknown or taken |
| `inbox PATH [--wait [--timeout S] \| --follow [--quiet S]]` | the pending entries, or "inbox: nothing pending", each headed `N<n> (TIME, KIND):` with KIND one of `answer to O3`, `comment on question O3, not an answer`, `picture asked for O3 (svg)` (on O<n> or P<n>), `comment on piece P4`, `word on P4: commit`, `proposed order of the planned pieces`, the close or abandon word, `answer U3 marked read: ledger user-ask PATH U3 --read --take N<n>` (the viewer's mark read on an ask's answer: `ref` `U<n>`, `read: true`, no text), a tree action (no `ref`; `action`, `item`, its own fields and `text`, `lib/ledger/inbox_action.rb`: `re-parent P3 under P5`, `park P3 until TRIGGER`, `merge P3 into P5`, `P3 is not a thread`, `open a thread under P3` with the title, `P3 is done: back to its parent`, `U1 is superseded by U3`, `open Z2 as a piece or a question` with the note, `keep Z2 noticed` with the reason, `U1 was acted on`; the `text` lines, then `file it: ledger ...` with the exact command of each way to file it, its `--take N<n>` filled in), `note` (`lib/ledger/hooks/entry.rb`, `KINDS`); polls the ledger's newest event id each second | `--wait` timeout exit 1 |
| `take PATH N<n>…` | `taken: …; pending: …`; one `take` event setting `taken_id` | unknown id; "already taken at TIME: another session filed it" |
| `waker PATH on\|off` | `waker on: ADDRESS`, status line; one `waker` event setting `ledgers.waker` (section 8) | a word but on or off |
| `piece PATH new\|P<n> [--status --route --title --what --context --done-when --evidence --after --for --problem --risk --plan --scope --awaits --verified-by --session --by X<n> --cause C --until CONDITION --claim --no-picture WHY --picture-pending WHY --picture-holds WHY --no-commit WHY --hold WHY --doing STEP --builds O<n>[,O<m>...]\|none --obsoleted-by P<n> --commits SHA[,SHA…] --uncommits SHA[,SHA…] --[no-]irreversible --gate "NAME: STATE (DETAIL)" --report FILE --diff [PATH] --dry-run]`, `piece PATH P<n> --announce FILE [--session S]`, `piece PATH P<n> --status back --handback [--report FILE]` | the new id (new), `claimed: P<n> from HOLDER` (`--claim`), the piece line (a deferred one with `— until: CONDITION`, an obsolete one with `— obsoleted by P<n>` after its title), status line; `--announce`: the one line `assessment recorded on PATH P<n>` (a `piece_assessments` row, section 1); `--handback`: on a piece out, status back and the one line `hand-back recorded on PATH P<n>`, on any other status nothing written and the one line `P<n> is STATUS; the hand-back changes nothing`, or with `--report` the report alone written and `P<n> is STATUS; report recorded, the status unchanged`, all exit 0 | target shape; no such piece; title, detail; scope grammar or a word not awaited; new without title; awaiting without problem and rated risk; no route and not kept; a return (`--status planned` from out or back) without `--cause` or with a cause not in `brief`, `split`, `depth`, `contract`, `env`; `--cause` on any other change; `--status deferred` without `--until` or with it empty, `--until` without `--status deferred` (any other status clears `until`); out without a session, or out under another holder; `--claim` on a new piece, with `--status`, without a session, or on a piece not out; verified without `--verified-by`; `--announce` on `new`, with any flag but `--session`, FILE unreadable, or a block refused (section 1), the reason a sentence; `--handback` on `new`, without `--status back`, with any other flag but `--report`, or on no such piece, the reason a sentence; `--hold` naming an open question the piece prepares (`prepares-waits`); `--builds` not `O<n>[,O<m>...]` or `none`, on no such question, on one answered, or on one another piece builds; `--status obsolete` without `--obsoleted-by`, `--obsoleted-by` without it, a replacement not `P<n>`, unknown, obsolete, dropped or the piece itself, or a piece out made obsolete (migration 012, section 1); an empty `--no-picture`; `--context TEXT` stores plain words in `pieces.context` (migration 026), shown as `— context: TEXT` right after the title and as the Context paragraph first on the piece's card, `--context ''` clears it; `--doing STEP` on a piece that is not out, back, or verified and uncommitted (`--doing marks a piece being worked on: out, back, or verified and not yet committed`; `--doing ''` clears it, shown as `— doing: STEP`, stored in `pieces.doing`, migration 024); (`--no-commit ''` clears it, shown as `— no commit: WHY`, stored in `pieces.no_commit`, migration 011); `--commits SHA[,SHA…]` appends the commits that landed the piece to the ones it holds, never replacing them, shown as `— commits: a1b2c3d, e4f5a6b` after `no commit`, stored in `piece_commits` (migration 013), an id of 7 to 40 hex digits kept lower-case, one already held or repeated ignored, a bad id refused, the write undone by `undo`; `--uncommits SHA[,SHA…]` deletes the `piece_commits` rows of the ids named (same id rules, each matched as held), refused for an id the piece does not hold and together with `--commits`, undone by `undo`, the piece's commit word unspent again once it holds none; (`--irreversible` sets `pieces.irreversible`, migration 014, shown as a bare `— irreversible` after `awaits`, `--no-irreversible` clears it); `--gate` not `NAME: STATE (DETAIL)` with STATE one of `queued`, `running`, `passed`, `failed` (one `piece_gates` row per name, a later state updating it and its `event_id`, shown as `— gates: NAME STATE (DETAIL), …`); `--report FILE` unreadable or its first line blank (one `piece_reports` row per piece, replaced by a later report: the first line as `status`, up to 12 lines after it as `body`, trailing blank lines dropped, shown as `— report: STATUS`; migration 015); `--diff`, and `--awaits` naming commit, capture the staged diff of the ledger's project, or with `--diff PATH` of PATH, a `git worktree` of the same repository (same `git rev-parse --git-common-dir`; any other path refused), (`git diff --cached --no-color --no-ext-diff`, `git write-tree`, run by the command, never by a hook) into the one `piece_diffs` row of the piece, a later capture replacing it (migration 022): the text is cut after its last whole line within 512 KiB, `size` keeping the whole length, `repo` the stamps file of the tree read, `place` and `branch` the checkout and its branch (migration 025); an empty index keeps a diff already held and prints `diff: nothing is staged; the one held stays`, and is refused when the piece holds none; a project that is no git working tree refuses `--diff` and is only said beside `--awaits`; `--picture-pending` with `--picture-holds`; checks (`pictures`: awaiting commit, deploy, push or merge without a before and an after or a reason; `pictures-fresh`: awaiting commit, deploy, push or merge, not `--picture-pending`, with a plan, detail or problem reworded since its latest picture) |
| `ask PATH O<n> --by P<n>\|none [--dry-run]` | the id, the question's line, status line: the `by` link of an open question set, changed or cleared (`none`), a write with its event, undone by `undo`; it takes no other flag but `--no-picture WHY`, which in the same call sets the question's no-picture why and drops the pending pictures a piece owed it; `--by P<n>` to a piece held on the question is refused (`prepares-waits`) | not `O<n>` of this ledger or not open; no `--by`; another flag; a placed picture with `--no-picture`; an empty why; `--by` dropped or not a piece; checks (`question-loop`) |
| `ask PATH O<n> --recommend "LABEL, why" --reason TEXT [--dry-run]` | the id, the question's line (`— recommendation changed from LABEL: REASON` after its `— recommend:`), status line: the recommendation of an open question changed in one event, the replaced one kept in `recommend_was` and the reason in `recommend_reason` (migration 030), so `show --json` carries `recommend_change: {from, reason}` and the viewer's card a muted *changed* line; no decision is filed, the recommendation is advice and not the user's word; a second change keeps the one it replaced; undone by `undo` | not `O<n>` of this ledger or not open (answered or closed); no `--recommend` or no `--reason`; LABEL not among the question's choices, or no why (the picker's G5 wording); the same recommendation; a question without choices; another flag, `--by` included (its own call); checks |
| `ask PATH QUESTION --title [--choices --by --items --see --problem --risk --recommend] (--mockup N \| --pending P \| --no-picture WHY) [--replaces O<n>] [--dry-run]` | the id, the line, a warning at 7–8 options, the picker card (dry run), status line | title, detail; problem and rated risk; empty question; not exactly one picture decision; pending piece missing or dropped; no picture of that name in the journal; `--by` dropped; option grammar; an option with no cost after `; ` (the `--items` question's answers too); `--items` without `--choices`; `--replaces` not open or with an untaken entry; checks |
| `answer PATH O<n> --decision [--date] [--take N…] [--replaces X<n>] [--dry-run]` | the id (`X<n>`), the decision line, the take line, status line | not open; empty decision; without `--take`, no message of the user's since the question was asked (below); unknown or already taken entry; checks |
| `word PATH --series 'P<n>...' --word commit[,push] [--quote TEXT] [--take N…] [--dry-run]` | `series word filed`, the series line (`series word: commit P7 P4, push — waiting for P7`), the take line, status line; one `word` event and a `words.series-filed` outcome; the rows consumed later, each by the `piece --awaits commit` write that finds the gate stamp matching the staged tree, which files the decision `P<n>: "commit" (series, QUOTE)` and the `led_to` edge in its own event (`words.series-consumed`, ref the piece) | a P<n> target with `--series`; a word other than commit and push; a piece named twice, not P<n>, not in the ledger, dropped, obsolete or already holding a commit; without `--take`, no message of the user's since the earliest named piece was asked; a quote on several lines |
| `word PATH (P<n> \| --series 'P<n>...') --word W --carried-by SESSION_ID --message ID [--date] [--dry-run]` | as `word` and `word --series`, the decision (or the series quote) carrying `carried by SESSION, message ID, TIME, TRANSCRIPT_PATH`; a `words.carried` outcome per piece. The user's word typed to another session (the carrier) replaces the hearing (`--take` and `--quote` are refused beside it); all of these hold, each refusal says `carried word refused, condition N name: why` and writes a `words.carried-refused` outcome (ref the piece when there is one): (1 grant) a message of the user's in this session's transcript, or an entry of the viewer, says `@NAME carry my word`, no later one `@NAME stop carrying my word`, and the standing grant is older than the word; (6 carrier) a peer message of NAME in this session's transcript (`origin.kind` peer, `origin.name`, `origin.from` the socket) comes from SESSION_ID, resolved by the `sessions` table (the rows of that socket, any time: one row is the session, several are told apart by the one transcript holding the message, else refused; the name is never the key) and the carrier's transcript is `projects/<dir of the row's cwd>/SESSION_ID.jsonl`, the same id in no other project directory; (2 source) ID is the `uuid` of exactly one record of that transcript (the peer message's `msg_id` is not it: it only appears in the carrier's send result); (3 typed) that record is a `user` record of `origin.kind` human, not `isMeta`, `isSidechain` or `isCompactSummary`, no `tool_result` block, or a `queued_command` attachment of origin human; (4 addressed) its text names `Ledger` or the repository's name, each piece and each word (`Ledger: commit P7`, never a bare `commit P7`); (5) it is newer than the await of the pieces (the earliest, for a series) and ID was not already consumed for a piece (a `words.carried` outcome or a decision holding `message ID,`); (8) an unreadable transcript, a line holding ID that is not JSON, or two records with ID is refused | missing `--carried-by` or `--message`; any condition above |
| `allow PATH ACTIONS [--until DATE] [--take N…] [--carried-by SESSION_ID --message ID] [--dry-run]`, `allow PATH --revoke [--take N…] [--carried-by SESSION_ID --message ID] [--dry-run]` | the standing grant (section 1, `grants`, 038): ACTIONS are `commit`, `push` and `merge`, comma- or space-separated, kept once each in that order; the one row of the ledger is made or replaced (`allowed: commit, push until DATE`), or deleted (`revoked: …`); `--until DATE` is its last day, held through its end; the take line, status line, whose clause is `auto: commit, push, merge until DATE`; one `allow` event; JSON v1 `grant` | no actions, an action other than the three (a rebase, a reset, a branch deletion, a tag are covered by no grant), `--until` not a date or already past or with `--revoke`, actions with `--revoke`; `--revoke` with no grant; the user's words missing, heard as `word` hears them: without `--take`, no message of the user's in this session's transcript since the last `allow` event that was no `--used` (a missing transcript is a warning); with `--take`, an entry that is a tree action (for a revoke, any but the viewer's `revoke`), unknown or taken before; with `--carried-by`, a word failing a condition of `word --carried-by` (the message names the ledger and each action, or `revoke`; newer than the last grant change; `--take` beside it is refused; a `words.carried` outcome with no ref) |
| `allow PATH --used ACTION --refs SHA,… [--pieces P<n>,…] [--dry-run]` | the line of one use of the grant, by the hooks (`lib/ledger/grant_use.rb`): a decision `by me`, noted `standing grant`, body `standing grant: ACTION P<n>… SHA…`, a `led_to` edge to each piece, and the awaits row of the word ACTION (with the scope lines of words no longer awaited) taken off each piece, as a word given there would; it is no word (`by me`), no change of the grant | ACTION not commit, push or merge; no grant that holds covering ACTION; no `--refs`; a piece that is not verified or not this ledger's |
| `word PATH P<n> --word W [--date] [--take N…] [--dry-run]` | the id (`X<n>`), the decision line, the piece line, the take line, status line | not P<n>; no piece; empty; `start` on a piece with a `--builds` question open (`P<n> builds O<m>: answer O<m> first`, the open ones listed); awaits no word; a word not awaited; without `--take`, no message of the user's since the piece's awaits were written (below); unknown or taken entry; checks |
| `user-ask PATH TITLE --quote TEXT [--under P<n>\|O<n>\|G<n>] [--new] [--said-in WHERE] [--dry-run]` | the id (`U<n>`), the ask's line `U<n> TITLE — asked`, status line; one `user-ask` event and an `asks.captured` outcome row | an empty or multi-line title; no quote; `--under` naming no such item or another kind; a title that reads as an earlier ask's (folded, without punctuation): `U<m> TITLE — STATE asks the same: read its answer there; --new files it again`, rule `ask-repeat`, recorded as `asks.matched-repeat`; the quote in no message of the user's is a warning, as for `goal` |
| `user-ask PATH --not-an-ask QUOTE [--said-in WHERE] [--dry-run]` | `not an ask: QUOTE`; an `asks.marked-not-ask` outcome row (detail: the quote, session: this one) in the journal, no event and no ledger row; the `ask-capture` Stop hook reads it | a title or `U<n>` with it, another move or filing flag with it, an empty quote or one holding a line break; the quote in no message of the user's is a warning, as for `user-ask` |
| `user-ask PATH U<n> --answer TEXT\|--read (--take N<n>\|--word QUOTE)\|--acted\|--by U<m> [--take N<n>] [--dry-run]` | the id, the ask's line with its new state, the take line for `--read --take`, status line; one `user-ask` event and an `asks.answered`, `asks.read-page` or `asks.read-word` (detail: the milliseconds since the answer), `asks.acted-on` or `asks.superseded` outcome row (ref: the item the ask sits under when a piece or a question) | not exactly one of the four moves; `--answer` on an ask not asked, `--read` on one not answered, `--acted` on one neither answered nor read, `--by` on one superseded or naming itself or no ask; `--read` with neither `--take` nor `--word`, or both (rule `word-gate`); a taken entry that is not a read entry (`ref` `U<n>`, `read: true`) of this ask, or taken before; a `--word` in no message of the user's in this session's transcript (rule `word-gate`; no transcript found is a warning); `--word` without `--read`; `--take` with `--answer`; with `--by`, a taken entry that is no supersede of this ask by that one, taken before or unknown; with `--acted`, one that is no acted-on of this ask (the user's confirmation, entry kind `acted-on`), taken before or unknown; the filing flags on an existing ask |
| `mockup PATH FILE\|DIR… --question O<n> [--name] [--replace]` | `placed …` per file, the question line, `viewer: /l/ID (…/m/ID/FILE)` (`the mockups at …`, one URL per name, with several); every name of the call is shown on the question, a DIR by its pick (`index.html` at its top, else its single page, else its single image or SVG; `FILE` is that file under the DIR) | neither `--question` nor `--piece`; `--before` or `--after` with `--question`; symlink; missing; nothing; a name `mockup:` cannot spell; a type not served; not open; a name already placed; `--name` with several FILEs, or not placed; a single file that is not a page, image or text; a DIR with no `index.html`, single page or single image |
| `mockup PATH FILE --piece P<n> --before\|--after [--replace]` | `placed FILE as P<n> ROLE`, status line; `--replace` takes the piece's earlier picture of that side away (its blob stays) | with `--question`; not P<n>; no such piece; not exactly one of `--before`, `--after`; more than one FILE (`--before` or `--after` takes one), or a directory; that side already placed, without `--replace`; symlink; missing; a name `mockup:` cannot spell; a type not served; a name already placed |
| `mockup PATH FILE --question O<n> --choice LABEL [--replace]` | `placed FILE`, the question line (the option followed by `— picture: NAME`), `viewer: …`; `--replace` swaps the option's picture (its blob stays) | no `--question`; with `--piece` or `--name`; not open; a question with `--items` ("answered item by item"); no `choices:`; a label the question has not (the labels are named); the option already has its picture, without `--replace`; more than one picture (a call places one name); and the refusals of a placed file (symlink, missing, a type not served, a name already placed) |
| `choice PATH O<n> (--add \| --drop) [--dry-run]` | the question line, the card (dry run), status line | not O<n>; not open; no choices; `--add` without ` = ` or with no cost after `; `; `--drop` unknown; option grammar; checks |
| `fact PATH TEXT [--until EVENT] [--dry-run]` | the id, the line, status line | no ` — pointer` (text and pointer split at the first ` — `); `--until` not `P<n>:commit` or `P<n>:verified`, a piece not in the ledger, or an event the piece has already reached (the line would expire at once); checks |
| `constraint PATH QUOTE --where W [--said-in WHERE] [--dry-run]` | the id, the line (ending `(said in: WHERE)` with `--said-in`), status line; the quote's warning (below) | empty quote; empty where; empty `--said-in` |
| `decide PATH TEXT --by user\|me [--note] [--date] [--rests-on F<n>,C<n>…] [--led-to P<n>,O<n>…] [--replaces X<n>] [--dry-run]` | the id (`X<n>`), the line, status line | by; empty; `--by user` with no message of the user's since the question its body opens with (`O<n>:`) was asked or the pieces it led to wrote their awaits (below); a target not this ledger's or of another kind; checks |
| `piece PATH new\|P<n>`, `ask PATH QUESTION\|O<n>`, `noticed PATH TEXT`, `goal PATH G<n>` (or a new block), `edit PATH Z<n>`, each with `[--parent CODE] [--next TEXT] [--return TEXT] [--trigger SPEC]`; `user-ask PATH TITLE\|U<n>` with `[--next TEXT] [--return TEXT] [--trigger SPEC]` | the tree fields of the item (section 1, The tree): `--parent` a `G<n>`, `P<n>` or `O<n>` it sits under (`none` takes it off), `--next` the step to take next, `--return` the point to come back to (an empty value clears either); with no other field given, the item is written with these alone (`ask PATH O<n>`, `goal PATH G<n>`, `edit PATH Z<n>`, `user-ask PATH U<n>`); every write of an item sets its `touched_at`; a parent given to an item that had none records `threads.opened` and a changed one or `none` records `threads.re-parented`, in the journal the command wrote (ref the item, detail `under CODE`; none for a dry run or the same parent again); `show PATH ID` prints `parent:`, `next-step:`, `return-point:`, `last-touched:` and, under `children:`, the items below it, two spaces a level, `ID title`, its JSON an item `tree: {parent, next_step, return_point, touched_at, children: [{id, title, children}]}` | not a `G`, `P` or `O` for `--parent`, or no such item in this ledger (another ledger's codes included); the item itself or one below it (`--parent P2 would put P1 under itself (P1 > P2 > P1)`, rule `tree-loop`); a piece dropped or obsolete; a goal, piece or question given a parent with no next step to come back to (`give P4 a next step first: --next`, rule `tree-next`: its `--next`, else a piece's doing line or plan; a noticed line or an ask is no thread opened and is not gated); a line break in a value; `--parent` on `user-ask` (an ask's parent is `--under`); the tree flags on `edit` of an id that is not a `Z<n>`; `--take N<n>` on `piece`, `ask O<n>`, `noticed` and `edit Z<n>` takes the viewer's tree action entry the write files (re-parent with `--parent`, park with `--status deferred --trigger`, done-and-back with `--status verified`, open-here with `piece new` or `noticed` and `--parent`), in the write's own event, and prints `taken: N<n>; pending: ...`; refused, with nothing written, for an entry that is no such action on that item with that parent or trigger, one taken before, an unknown one, and for a write that files no action |
| `noticed PATH TEXT [--until EVENT] [--dry-run]` | the id (`Z<n>`), the line, status line | empty; `--until` as for `fact` |
| `retire PATH F<n>\|Z<n> --why WORDS [--take N<n>] [--dry-run]` | `retired: ID`, status line; the line is out of the live lists, in the history and `show --all`; `--take` on a `Z<n>` takes the viewer's `open` entry of that line in the write (a session writes the piece or the question first, then retires the line with `opened as CODE`) | not `F<n>` or `Z<n>`; no such fact or line; empty or missing `--why`; one already retired or done; `--take` on a fact, of an entry that is no `open` of that line, taken before or unknown |
| `criterion PATH new --text T [--goal G<n>]`, `criterion PATH D<n> (--met E \| --unmet W \| --unmark \| --text T \| --goal G<n>) [--dry-run]` | the id (new), the line, status line; `--unmark` takes a mark `[x]` or `[-]` back to `[ ]`, its evidence or why cleared; `--goal` ties the criterion to a goal of the ledger (a new one to the latest goal not done by default) | not D<n>; empty value; no such criterion; no such goal; not one of `--met`, `--unmet`, `--unmark`, `--text`, `--goal`; `--unmark` on a criterion not marked; checks (`criteria-pieces`) |
| `edit PATH ID --text T [--dry-run]`, `edit PATH F<n> [--text T] [--pointer W]`, `edit PATH F<n>\|Z<n> --until EVENT` (an empty EVENT clears it; alone or with the words), `edit PATH Z<n> --keep WHY [--take N<n>]` (the user keeps the line: `kept_why`, migration 037; the line stays live and every list shows it `[kept: WHY]`; `--take` takes the viewer's `keep` entry whose text is that reason), `edit PATH goal [--text T] [--short S] [--context C] [--dry-run]` | the line, or each goal field changed (`Title:`, `In short:`, `Context:`), status line | unknown or other kind of id; a `P<n>` (its detail is `piece --what`'s); empty text; `goal` with none of its three; a fact with neither `--text` nor `--pointer`; `--keep` on another than a noticed line, empty, on a line already kept or out of the live list; `--short` or `--context` on another id, `--pointer` on another than a fact, `--until` on another than a fact or noticed line or on one done or retired, or as for `fact`; checks |
| `renumber PATH OLD NEW [--dry-run]` | NEW, `renumbered OLD -> NEW: its heading and N reference(s)`, status line | shapes; kinds differ; same; OLD heads nothing; untaken entry about OLD; NEW given before (counter) or referenced; checks |
| `undo PATH [--dry-run]` | `undone: ADDRESS is back as it was before E<n>`, status line | nothing to undo; a row changed since |
| `restore PATH [--to E<n>] [--dry-run]` | `restored: ADDRESS is back as at E<n>`, status line; without `--to` the ledger's last ten events (`E<n>  time  actor  command  summary`) | no `--to` (it lists them); E<n> not this ledger's; nothing after it; a row changed since |
| `purge L<n> [--confirmed]` | a closed ledger removed from the journal, irreversibly: the journal is first copied (SQLite online backup) to `journal.db.before-purge-L<n>-YYYYMMDD-HHMMSS` beside it, then one transaction deletes every row of the ledger in every table (`lib/ledger/purge.rb`, in child-first order; a test fails when a table pointing at a ledger is not listed), then the `picture_blobs` its pictures pointed to that no remaining picture points to (a content another ledger placed stays); prints `purged L<n>: PLACE NAME, closed TIME`, the row count per table and `backup: PATH`. No event is written (nothing remains to hold one) and `undo`, `restore` cannot take it back: the backup is the way back. Without `--confirmed`: `would remove L<n>: …` and the counts, exit 2, nothing written | not `L<n>`; no such ledger; a live ledger; the backup name exists; no `--confirmed` (exit 2 after the counts) |
| `prune-pictures [L<n>] [--older DAYS] [--confirmed]` | the pictures nothing names, placed more than DAYS ago (7), listed as `L<n> OWNER NAME [(N files)] BYTES bytes placed DATE`, then `would remove N picture rows, N stored contents, N bytes`, exit 0, nothing written. With `--confirmed`: the journal copied (SQLite online backup) to `journal.db.before-prune-YYYYMMDD-HHMMSS`, then one transaction deletes those picture rows and every `picture_blobs` row no picture points to; prints `removed ...`, `backup: PATH` and that `ledger vacuum` shrinks the file; `nothing to prune` (no backup) when there is none. No event: `undo`, `restore` cannot take it back, the backup is the way back | the backup name exists (`nothing pruned`); L<n> unknown or not an id; a negative `--older` |
| `vacuum [--dry-run]` | the journal file compacted: a write lock is first taken and released at once (5 s busy timeout, `lib/ledger/vacuum.rb`), then the journal is copied (SQLite online backup) to `journal.db.before-vacuum-YYYYMMDD-HHMMSS` beside it, then `VACUUM` and `PRAGMA wal_checkpoint(TRUNCATE)` run; prints `before:` and `after:` (bytes on disk, journal plus `-wal`, and the logical size) and `backup: PATH`. No event is written and `undo`, `restore` cannot take it back: the backup is the way back. With `--dry-run`: `page_count`, `freelist_count`, `page_size`, the logical size and the bytes on disk, nothing written | the backup name exists; another session holds the write lock (`another session is writing the journal; try again`; no backup is made) |
| `gate-stamp [PATH] [--tree TREE]` | `stamped TREE`: the tree id of PATH's git index (the current directory by default) appended to `<journal dir>/stamps/<repo id>` (last 50 kept; repo id = first 16 hex digits of SHA-256 of the real path of the repository's common git directory, shared by its worktrees), when it equals TREE (taken by the gate before it ran; the index tree itself when omitted). When it does not, `nothing stamped` on stderr, exit 0, nothing written. Not a ledger word: no journal is opened (`lib/ledger/gate_stamp.rb`) | PATH not a git working tree |
| `githook install\|uninstall PATH`, `githook check` | install: the pre-commit hook of the repository at PATH, in `.git/ledger-hooks` with core.hooksPath set there (the other hooks linked, `.git/hooks/pre-commit` chained), or in the directory the repository's own core.hooksPath names (its pre-commit moved to `pre-commit.ledger-previous` and chained); uninstall puts the previous state back; both idempotent (`already installed`, `not installed`). `check`, which the hook runs on the current directory: exit 0 when the staged tree is stamped; else exit 1 with one sentence when `CLAUDECODE` is set, or one warning line and exit 0 when it is not (`lib/ledger/githook.rb`) | PATH not a git working tree; core.hooksPath set outside the repository's own config; `pre-commit.ledger-previous` already exists; an action but install, uninstall or check |

`help [WORD]`, `--help` and `-h` in place of WORD, or no word at all,
print the words by section with each one's SUMMARY (`lib/ledger/help.rb`);
`help WORD` and `-h` or `--help` among a word's arguments print its
synopsis, summary and described options. Help is an answer: standard
output, exit 0, nothing read. An unknown word stays a usage error.

Beside the ledger's own words, the launcher takes `bin/ledger hook
NAME` (section 7).

**The user's words come from the user's messages.** A command run by
a session reads that session's transcript (`lib/ledger/transcript.rb`):
`$CLAUDE_CODE_SESSION_ID`, its file `<session id>.jsonl` under
`$CLAUDE_CONFIG_DIR/projects/` (`~/.claude/projects/` by default), in the
directory the current one names with every character but a letter or
digit made a dash, else in any project directory (a session started in
the checkout runs its commands in a worktree; a delegate's commands
carry its parent's id and read the parent's transcript). A message of
the user's is a record of type `user` with no `isMeta`, `isSidechain` or
`isCompactSummary`, no tool result, and an `origin` of kind `human`; a
record without an origin counts unless it opens as a relayed one does
(a reminder, a task notification, a peer session's message, an
interruption, a summary). `word`, `answer` and `decide --by user` without
`--take` are refused unless such a message is newer than the ask
(`lib/ledger/asked_since.rb`): for `answer` and a decision whose body
opens with `O<n>:`, the event that inserted the question; for `word` and
each piece of `--led-to`, the newest event that wrote one of the piece's
`piece_awaits` rows, else the event that added it; a decision with
neither passes on any message of the user's. With `--take` the
viewer's entry is the proof. The quote of `new --goal`, `goal --quote`
and `constraint`, folded as `brief-constraints` folds it
(`lib/ledger/text/fold.rb`), must stand in a message of the user's;
otherwise a warning on standard error (`WORD: warning: the quote is in
no message of the user's …`), the write done, exit 0, unless `--said-in
WHERE` names where it was said: stored in `said_in` (016), shown on the
line. No transcript found: `WORD: warning: no transcript of this session
found …`, nothing checked, the command goes on.

**Every prose item has a writer.** A journal has no hand edit, so each
item is written by a command: `criterion new --text` and `criterion D<n>
--text` for Done when, `edit ID --text` for an `F`, `C`, `X` or `O` item
(a fact's text, a constraint's line, a decision's body, a question's
detail), a noticed line and the latest Goal's title. The Goal quote stays
append-only through `goal`. `new` writes the placeholder criterion
`D1: <a check something other than opinion can pass>`, which `criterion
D1 --text` then replaces. `edit PATH goal` sets the latest Goal block's
title (`--text`), In short (`--short`) and Context (`--context`), one or
more, its quote untouched; `goal PATH G<n> --done EVIDENCE` and
`--undone` set and clear a block's done mark. An `Out of scope,
noticed` line has no id printed in the Markdown: a `Z<n>` row id, shown by
`show --json` and `show PATH Z<n>`, which `edit Z<n> --text` takes. A
piece's detail has one writer, `piece P<n> --what`: `edit` refuses a P
id, one writer per column.

## 5. The check rules

`check` runs the rules below on a `Ledger::Snapshot`, in this order
(`lib/ledger/checks/runner.rb`, each rule in its module under
`lib/ledger/checks/`); `--final` adds the last five, and `close` adds
its own (no entry of the viewer pending). `--fix-hints` prints one hint
per rule, its commands spelled for `bin/ledger`
(`lib/ledger/checks/hints.rb`).

| Rule | Checks | Home |
|---|---|---|
| goal-titled | each Goal block's Title passes the title rule | `checks/goal.rb` |
| goal-revision | a revised Goal quotes at least 4 words | `checks/goal.rb` |
| criteria | at least one criterion | `checks/criteria.rb` |
| open-choices | no option with a colon, no drop or ignore option, items only with choices; the cost of an option is not a check but a refusal of `ask` and `choice --add` (`Text::Options.cost_problem`), so a journal holding unpriced options still passes every write | `checks/open.rb` |
| open-described | problem and risk; once answerable, `X = …` for each option and a recommend | `checks/open.rb` |
| open-picker | the picker grammar, on every open question, and no two open questions offering the same options | `checks/open.rb`, grammar in `text/picker.rb` |
| self-routed | no piece in flight, awaiting no word, routed `peer:` to the ledger's own project | `checks/pieces.rb` |
| links | every link names a row of this ledger, and neither `after` nor `parent` loops | `checks/links.rb` |
| prepares-waits | no open question prepared (`--by`, or a pending picture) by a piece that is planned and whose hold names that question (`O<n>` in the text; a hold's O ids are never released by a piece settling): the question waits on the piece and the piece on the user's answer, which the viewer withholds while the piece prepares it; the detail is `O12 is prepared by P14, which is held on O12 ("…"): have P14 build it, `ledger piece PATH P14 --builds O12` then `ledger ask PATH O12 --by none``; the write path compares it, and `ask --by` and `piece --hold` refuse the link that would make it before the rule does | `checks/prepares_waits.rb`, `commands/prepares.rb` |
| question-loop | no open question asked `--by` a piece that is not settled and awaits any word of the user's (start, commit, other, …): the question would wait on the piece and the piece on the user; the detail is `O6 waits on P81, which waits on your start: clear the link with ledger ask PATH O6 --by none, or give P81 its word`; a plain check and `--final` both fail; the write path compares it, so an `ask --by` or a `piece --awaits` that makes the loop is refused | `checks/loops.rb` |
| pieces-awaits | `start` only on a planned or kept piece, a finishing word on a settled one, a scope only for a word awaited | `checks/pieces.rb` |
| pictures | a piece awaiting commit, deploy, push or merge has a `before` and an `after` placed (`mockup --piece`) or a `no_picture` reason; `start` and `other` are exempt, a word given leaves with its awaits row; the detail is `no before/after: P4 (awaits commit; has before)` | `checks/sides.rb` |
| pictures-fresh | no picture older than what it shows: a piece with a picture whose plan, detail or problem, an open question with a picture whose detail, problem or choices (added, dropped or reworded) differ from what they held when its latest picture was placed, a field then empty not counted; the detail is `P81: plan, problem changed after its last picture (2026-11-22 09:45)`; a warning only (`warn` line, the rule passing) on a plain check, a failure on `--final`; a piece with `picture_pending` is announced instead on a plain check, `P81: picture being redrawn (WHY)`, and still fails `--final` while stale; the write path compares only stale pieces awaiting commit, deploy, push or merge and not pending, `P81 (awaits commit): … — set --picture-pending WHY, --picture-holds WHY, or place a new picture first`; a piece's `picture_holds_at`, while `picture_holds` is set, stands for its last picture when later | `checks/fresh.rb`, times in `stamps.rb` |
| pictures-options | an open question where some options have a `picture` and others none: `O19: no picture for options A, C`; always passing (a `warn` line on a plain check and on `--final`, never a failure), and never compared by the write path | `checks/option_pictures.rb` |
| unopened-untouched | a live noticed line or a planned piece whose `tree.touched_at` is 14 days old or more (`Ledger::ThreadFlags::UNOPENED_MS`): `Z3: unopened and untouched: drop it, or open it`; never a failure (a `warn` line on a plain check and on `--final`), never compared by the write path | `checks/threads.rb`, `thread_flags_growth.rb` |
| side-goals | a goal with more than three live goals under it by the `parent` edge (`SIDE_GOALS`): `G1: 4 side goals: split one into its own root, or close`; never a failure, never compared | `checks/threads.rb`, `thread_flags_growth.rb` |
| thread-untouched | a goal, piece or question untouched for 7 days or more (`STALE_MS`) with a live thread directly under it: `P13: untouched with 1 live threads under it: split one into its own root, or close`; never a failure, never compared | `checks/threads.rb`, `thread_flags_growth.rb` |
| duplicate-goal | another live ledger at the same place whose goal has the same title or quote once case and punctuation are set aside: `G2: same goal as L7 (/work/x/LEDGER-two.md): keep one, close the other`, on both ledgers; needs the journal (`Derive.read`), so a Derive from a Snapshot alone has none; never a failure, never compared | `checks/threads.rb`, `thread_flags_twins.rb` |
| criterion-goal-done | a criterion not met (unmarked, or marked not met) whose goal is done: `D2 unmet, but G1 is done`, one line per goal; a warning rule that announces its note and never fails a check, `--final` or a write | `checks/criterion_goal.rb` |
| parent-closed | a live ledger whose parent ledger (`ledger_relations`) is closed: `L3 ADDRESS G2 "TITLE" (closed): close this ledger or move it (under)`; a warning rule that announces its note and never fails a check, `--final` or a write; needs the journal (`Derive.read`) | `checks/parent_closed.rb` |
| titles | pieces in flight and open questions: the title rule | `checks/pieces.rb`, `checks/open.rb` |
| details | a detail not mostly ids | same |
| codes | no code of one or two capitals and digits (W1, S4) standing alone whose letter is not a kind (P O D C F X N Z E L G U), unless an open question's `— see:` names an item whose words hold it; read in the latest Goal block's title, short and context (its id `G<n>` in the detail), pieces in flight (title, detail, problem, plan), open questions (title, detail, problem, risk, recommend), decisions (body, note), facts (text, pointer), constraints' where and noticed lines; not in the Goal quote, a constraint's quote, double quotes, `` `code` `` or a URL; the detail is `ID: CODE, …`; a write is refused only for a code it adds (section 2) | `checks/codes.rb`, tokens in `text/codes.rb` |
| pieces-order | out, back or verified only once `after` is settled; none waits for a dropped piece | `checks/pieces.rb` |
| criteria-pieces | no criterion met while a piece serving it is unfinished | `checks/criteria.rb` |
| case-rated | a rated risk on every open question and on every piece awaiting a word, a problem on that piece, Title and In short on the latest Goal | `checks/open.rb`, `checks/pieces.rb`, `checks/goal.rb` |
| verified-by | a verified piece is not verified by its own route | `checks/pieces.rb` |
| final-pieces | `--final`: none planned, out or back | `checks/final.rb` |
| final-deferred | `--final`: none deferred, each named with its condition, `deferred: P6 (three closures)` | `checks/final.rb` |
| final-awaits | `--final`: no word owed | `checks/final.rb` |
| final-criteria | `--final`: every criterion `[x]` with evidence or `[-]` with why | `checks/final.rb` |
| final-commits | `--final`, a warning, never a failure: a piece given its commit word (a decision by user `P<n>: "…commit…"` with a `led_to` edge to it) that holds no commit | `checks/final.rb`, `commit_word.rb` |

What no rule has to say, because the schema makes it impossible
(section 1): ids unique per ledger, a status, a mark, a model, an effort
or an await word outside its list, a piece without a route (or a kept
one with one), a verified piece without evidence or without
`verified_by`, an out piece without its claim, a risk outside 0 to 10, an
empty pointer, Goal quote or Goal field, or done-when, a link, a `see` or a
picture with the wrong number of targets, a link whose ends are not the
kinds its edge allows. A line that does not parse cannot exist: no line
is stored.

## 6. JSON v1 for readers (U4)

Every JSON output is one object whose first key is `"schema": 1` and
second `"kind"`. A reader refuses a schema number it does not know (hard
error). The viewer reads this through `Ledger::Read` in-process, and any
other reader through `--json`; the hooks read the `Snapshot` and the
`Derive` of a ledger directly and need no JSON.

- `check --json`: `{schema, kind: "check", reports: [{name, ok, detail}],
  status}`.
- `status --json`: `{schema, kind: "status", line, criteria: [met,
  total], pieces: {verified, live, kept}, out, back, blocked,
  deferred: [{piece, until}], stalled, unsent: [{piece, minutes}],
  waiting, preparing: [[O, P]], words: [{piece, words}], from_viewer,
  propose_close}`.
- `match --json`: `{schema, kind: "match", path, match: null \| {place,
  address, code, title, score, shared: [word], here}}`; `shared` the words
  in common, sorted, `here` the best score at PATH's place.
- `survey --json`: `{schema, kind: "survey", dir, ledgers: [{address, status,
  inbox: [{id, text}]}], peer: null \| {name, pieces: [{ledger, id, line}]}}`.
- `stats --json`: `{schema, kind: "stats", groups: [{route, pieces,
  unsent, returns: {cause: count}}], assessments: {by_axis: [{axis,
  dispatches, pieces, verified_first, returns}], by_model: [{model,
  …}]}}`.
- `show PATH ID --json`: `{schema, kind: "item", item}`, the item's
  object below; `show PATH ID` prints its scalar fields as `key: value`,
  lists joined by ` | `, and a piece's returns one a line, `return:
  CAUSE, from STATUS, TIME`.
- `show PATH --json`: `{schema, kind: "ledger", …}`:

| Key | Content |
|---|---|
| ledger | `{id, address, place, name, project, url_id, updated_at, closed_at, parent, related, children, seen_at}` (`seen_at`: the user's last mark of the ledger as seen, null for none) (`updated_at` is the last event's time; `parent` null or a link `{id, address, closed, goal, goal_title, goal_done}` to the ledger this one is a subproject of, `goal` the parent's goal it serves or null; `related` and `children` lists of links, the children's `goal` the goal of this ledger they serve; derived from `ledger_relations` at each read, so `closed` is the other ledger's now) |
| goals | `[{id, parent, stamp, date, revised, title, short, context, quote, done, done_evidence}]` (`id` is `G<n>`, `done` a boolean, `done_evidence` null while active) |
| criteria | `[{id, mark, text, evidence, why, goal, line}]` (`goal` is `G<n>` or null, 036) |
| constraints | `[{id, text, quote, where, where_kind, line}]` (`where` is the line after `"QUOTE" — `; both null when the line has another shape) |
| facts | `[{id, text, pointer, pointer_kind, until?, line}]` (the live ones; `until` is `P<n>:commit` or `P<n>:verified` while the fact waits for it) |
| decisions | `[{id, date, body, by, note, subject, line}]` (`id` is `X<n>`) |
| links | `[{kind, from, to}]`, visible ids at both ends |
| closed_questions | the `questions` shape plus `closed_at`, the rows with `closed_at` set, oldest first (the graph page reads them) |
| pictures | `[{name, files: [{path, type, size}]}]` |
| pieces | `[{id, parent, status, kept_reason, until, route: {model, effort, skills, peer} \| null, route_text, title, detail, context, done_when, evidence, after: [P], for: [D], awaits: [{word, what}], scope: [{word, text}], problem, risk: {rating, text}, plan, verified_by, claim: {session, since} \| null, irreversible, step_risk, work_risk, ready, hold, doing, ready_since, unsent, stalled, touched_at, settled, brief: {version, at} \| null, criteria: [{text, mark, evidence}], returns: [{cause, from, at, actor}], assessments: [{at, actor, session, what, why, model, effort, axis, axis_level, risk: {rating, text}, mode, mode_attended}], gates: [{name, state, detail, at}], report: {status, lines: [line], at} \| null, diff: {tree, repo, place, branch, size, text, at} \| null, pictures: [{role, name}], no_picture, picture_pending, attachments: {picture, page, figure, diff}, builds: [{question, decision, text}], chosen_in: {question, title, decision} \| null, obsoleted_by, commits: [sha], line}]` (`gates` one per name in the order first recorded, `at` the time of its state; `report` the helper's last report, `lines` the ones after its status line; `diff` the staged diff captured for its commit word, `text` cut when `size` (bytes of the whole) exceeds it, `repo` naming the gate stamps file beside the journal that the viewer reads, `place` the checkout's top directory and `branch` its branch (each null on a capture made before migration 025, `branch` also on a detached HEAD), `null` when none was captured; `step_risk` the highest step risk of the words it awaits, start 0, commit 1, merge 2, push 4, deploy 5, 3 more when `irreversible`, capped at 10, null when it awaits none of them (`lib/ledger/text/step_risk.rb`); `work_risk` the `risk_rating` of its last assessment when that one is rated, else its own `risk_rating`, null when neither is; `commits` the ids that landed the piece, oldest first, `[]` when none; `returns` and `assessments` oldest first, `pictures` before first; `attachments` on a piece and on a question how many things each carries to look at, by kind, every key an integer (0 for none): `picture` an image or screenshot (`.svg .png .jpg .jpeg .gif .webp`), `page` an HTML mockup, `figure` a text figure (`.txt`), each counted by the file its name opens on (`Pictures.pick`; a name that opens on nothing counts for none), a piece's from its `pictures` and a question's from its own `pictures` (an option's picture is drawn in the option and not counted), and `diff` 1 for a piece with a captured diff, always 0 on a question (`lib/ledger/render/json_attachments.rb`); `builds` the questions the piece builds, `decision` the `X<n>` that answered it and `text` its body, both null while it is open; `chosen_in` `{question, title, decision}` of the answered question whose answer led to the piece (the one it builds, else the one a decision with a led_to edge to it answered), null when none did; `context` the plain words of `--context`, null when none; `obsoleted_by` the `P<n>` replacing an obsolete piece, else null) |
| questions | `[{id, parent, title, detail, problem, risk: {rating, text}, recommend, recommend_change: {from, reason} \| null, choices: [{label, effect, cost, text, picture?}], items, by, see: [ids], pictures: [{name} \| {pending}], attachments: {picture, page, figure, diff}, preparing: P \| null, preparing_status, held_by: P \| null, asked_since, line}]` |
| refs | `{id: {kind, line}}` for C, D, F, P and X |
| asks | `[{id, parent, title, quote, state, under, answer, asked_at, answered_at, read_at, acted_at, read_by, superseded_by, repeat_of}]`, oldest first (032); `under` is `P<n>`, `O<n>`, `G<n>` or null; times as ISO 8601 or null; `superseded_by` and `repeat_of` are `U<n>` or null |
| tree | `[{id, parent, next_step, return_point, touched_at, trigger, flags}]` (033; `flags` `[{rule, text}]`, the thread rules' flags on the item, empty for none; `trigger` null, or `{spec, state, armed_at, fired_at, picked_at}`, the times ISO 8601 or null): the tree fields of every item written, in the order they were first written, `id` the visible id (a noticed line's `Z<n>` too), `parent` the id above it (an ask's the item it sits under) or null, `touched_at` ISO 8601; the parent edges are not in `links` |
| grant | `{actions, until}` while the standing grant holds (038): `actions` the list of `commit`, `push` and `merge`, `until` its last day, `YYYY-MM-DD`, null for no end; null for none or one ended |
| series | `[{event, words, quote, pieces, waiting_for, line}]`, the series words still waiting (034): `words` the list of `commit` and `push`, `pieces` those whose commit word is still to come, `waiting_for` a `P<n>` to await commit, `the commit of P<n>` or `the push`; each piece of `pieces` above also carries `series: [line]` |
| noticed | `[line]` (the live ones) |
| noticed_items | `[{id, parent, line}]`, the same live lines in the same order, `id` the line's `Z<n>`; a line the user kept also holds `kept_why` (037) |
| inbox | `[{id, at, ref, payload, malformed, taken, taken_at, taken_by}]` |
| asked | `{"O3": since, "P4:commit": since}` (derived, section 3) |
| status | the status line |
| fails | `[{name, detail}]` |
| moved_since | only with a time (`show --json --since WHEN`, `Ledger::Read.ledger(since:)`): `{since, for_you: [{code, title, change, at}], moved: [...]}`, below |

**The parent of an item.** A goal, piece, question, ask and noticed line
each carry `parent`, the id of the item it sits under (the `tree`
table's edge: a parent link, an ask's `under`), or null, right after its
`id`; `tree` rows keep the same value. The `noticed` list stays plain
words, so `noticed_items` carries the id and parent of each line.

**Moved since.** What moved in a ledger after a time, read from its
events (the rows each event wrote) and the `triggers.fired` outcome
rows, not from `touched_at`, which a write of the user's own pieces
moves too (`Ledger::MovedSince`). Each item that changed comes once, in
one of two lists, newest first, as `{code, title, change, at}`:
`for_you` holds what asks something of the user and still does when
read (a question asked and still open, `asked`; a piece put to the
user's word that still awaits it, `your word: WORD`; an ask answered and
not yet read, `answered`; a trigger fired, `trigger fired`), `moved`
everything else, `change` the one that added the item (`added`, `asked,
then closed`) else its latest: a piece's `OLD → NEW` status, `closed`,
`done`, `retired`, a criterion `met`, `not met` or `unmarked`, `brief
filed`, `returned` and the like for what hangs off a piece, `removed`,
or `edited`. An item with a change for the user is in `for_you` only.
Changes with no row of an item (links, the tree's own rows, the
counters) are not counted. `--since` takes `YYYY-MM-DD[ HH:MM[:SS]]`
(local time) or `seen`, the last mark of the ledger.

`line` is the item's line exactly as `show` prints it, so a reader never
rebuilds one. Times are ISO 8601 in local time with the offset.

**Pointer kinds.** A fact's `pointer` and a constraint's `where` carry
their kind (`text/pointer.rb`), so a reader draws them without parsing:
`url` (the whole pointer is an `http` or `https` URL), `path` (one word
holding a `/` or ending with a file extension, optionally `:line` or
`:line-line`), `turn` (`turn` followed by text: said in the
conversation), `text` (anything else). The kinds are tried in that
order. No pointer is refused for its form. The viewer draws a URL as a
link opening a new tab, a path in monospace titled `file`, a turn as
written titled `said in the conversation`, free text unchanged.

**The index document.** `{schema, kind: "index", ledgers}`, one entry
per ledger, live first, then by `updated_at`, newest first: `id`,
`address`, `project`,   `title`, `short` (of the latest Goal),
`created_at`, `updated_at`,   `closed_at`, `parent`, `related`, `children`
(as in the ledger header), `seen_at`, `status` (the status line),
`waiting` (the open questions   answerable now), `words` (the pieces
awaiting a word) and `pending`   (the inbox entries not taken).

## 7. Hooks, the launcher and the resume view

**The launcher.** `bin/ledger` (POSIX sh, `#!/bin/sh`) resolves its own
checkout, picks the interpreter — `$LEDGER_RUBY` when set (refused,
exit 1, when it is not executable), else `/usr/local/bin/ruby` when
executable (the native port, where the Linux-compat side's own `ruby`
is another build), else `ruby` on `PATH` — and execs it with
`BUNDLE_GEMFILE`, `BUNDLE_LOCKFILE` and `BUNDLE_FROZEN=true` exported
for the checkout, `-rbundler/setup`, `-I lib`. The lockfile is named
because one inherited from another project's bundle beats the one
Bundler derives from `BUNDLE_GEMFILE`, and that project's lockfile
would be rewritten with this checkout's gems; frozen, a lockfile that
does not match stops the command instead of being rewritten. The three
are exported before every path, the no-bundler hooks included, since a
leaked `RUBYOPT` can load bundler there too. For the words that need no bundle, `hook heartbeat`,
`hook journal-write`, `hook edit-record`, `hook stamp` and `hook viewer-guard`, it passes `-I lib` alone: measured 2026-11-20 on
`/usr/local/bin/ruby`, a bare start is 0.03–0.06 s, `-rbundler/setup`
0.11–0.19 s, Sequel loaded and a database opened 0.20 s, and the
heartbeat runs after every Bash call. Sessions run it from the Bash
tool; the hooks run it from the Linux side, where `/usr/local/bin/ruby`
is the native port reached by absolute path. A launcher failure exits
1, never 2: a hook's 2 would block the session.

`ruby` on `PATH` from the Linux side is Linux ruby 3.3.8 without the
bundle's native sqlite3: that fallback fails there, and the code's
Ruby 3.4 idioms (`it`) fail on it anyway. Recorded, not designed
around: the user's decision.

**Registration.** The orchestration skill registers the hooks: thirteen
in its SKILL.md front matter (PostToolUse, PreToolUse and Stop),
`session-start` in its `hooks.json` (SessionStart, no matcher, through
the skill's `ledger-hook.sh`); `stamp` is the user's to register (README, The
waker). Each command finds the tool by PATH and is a no-op without it:
`command -v ledger >/dev/null 2>&1 || exit 0; exec ledger hook NAME`. On this host `ledger` is the relative symlink
`~/bin/ledger -> ../Repos/ledger/bin/ledger`; the launcher follows the
chain with `readlink` to find its checkout.

Each hook reads the payload on stdin, writes no ledger (`session-start`
and `stamp` write the waker's session tables, section 8; `commit-record`
writes through `piece --commits`), and
turns any error of its own into exit 0. The session's ledgers
are the live ledgers whose `place` is the
payload's `cwd`, `cwd/.claude`, or its `scratchpad_dir`.
`CLAUDE_CODE_SESSION_ID` is set in the Bash tool's environment, so the
claim (U12) needs no `--session` in the common case. Stop starts Ruby
once per hook (`finish`, `inbox`, `uncommitted`, `status-stop`, `ask-capture`, and
`stamp` where registered); section 9 records merging them as an
objection.

| Hook (event, matcher) | Reads | Does |
|---|---|---|
| `heartbeat` (PostToolUse, Bash) | the tool output | a command naming `ledger … check\|status`: the last `Status (TITLE) —` line as `systemMessage`, its title naming the ledger. Stdlib only, no bundler, no Sequel: a bare interpreter start after every Bash call (the launcher's rule above) |
| `brief-constraints` (PreToolUse, Agent) | `constraints.quote` of the session's ledgers | deny a brief naming a path a constraint's quote names without carrying the quote (whitespace and case folded) |
| `brief-piece` (PreToolUse, Agent) | the prompt's header, the session's ledgers' pieces | with a live ledger: deny a prompt with no `Piece: PATH P<n>` line between its BRIEF line and the first blank line after it, or naming a piece that is neither ready nor out under the dispatching session (`claimed_by` = `session_id`) (relative or non-.md path refused naming it); `Piece: none — WHY` passes; a writing dispatch (`Tools:` not Read/Grep/Glob alone and `Permissions:` not read-only) whose tool input lacks `isolation: worktree` is denied naming `P<n> of ADDRESS` while another piece of the session is `out` and was let through as writing (`dispatches/SESSION_ID` beside the journal file, `ADDRESS<TAB>P<n>` lines); readers always pass; no live ledger: pass |
| `delegate-seen` (PreToolUse and PostToolUse, any tool) | `agent_id`, `session_id`, `tool_name`, `agent_transcript_path` or `transcript_path`, the head (64 KiB) of the agent's transcript (`subagents/agent-ID.jsonl`), the Bash command, `delegates/SESSION_ID` beside the journal file | a call with `agent_id`: on the agent's first call the `Piece: PATH P<n>` and `Gates:` headers of its brief bind it to the piece (a `B` line: time, agent, address, piece, the brief's gate commands); every call of a bound agent is a `C` line (time, agent, pre or post, tool, the named gate command a Bash call runs); no `Piece:` header, no transcript or a call of the session itself (no `agent_id`) records nothing. A session's file untouched for seven days is removed when another is written. Answers nothing, denies nothing, never opens the journal: stdlib only, no bundler. `Ledger::Delegates` reads the files (the viewer: each piece's `seen`, and a ledger's version moves with it) |
| `journal-write` (PreToolUse, Bash) | the command words | deny a command that writes the journal by hand: `sqlite3` on it without `-readonly`, a redirect, `cp`, `mv`, `rm`, `install`, `tee` onto it or its `-wal`/`-shm`, `sed`, `perl` or `ruby` in place, interpreter code opening it; a segment whose program is the launcher passes; the refusal names the `bin/ledger` commands. Stdlib only |
| `finish` (Stop) | snapshot, checks | a ledger with a piece, none planned, out, back or blocked, none awaiting a word and no question open, that fails `--final`: refuse once with the FAIL lines and the finish steps; a ledger failing only `final-deferred`, or `final-deferred` and `final-criteria` where every criterion named is unmarked and served by deferred pieces among its unfinished ones or by no piece, lets the stop through, the session waiting on the event as it would on the user; on the retry the stop goes through |
| `inbox` (Stop) | inbox entries | pending entries refuse the stop once, verbatim, with the filing steps; on the retry the stop goes through |
| `status-stop` (Stop) | the session's ledgers' pieces and status line, `status/SESSION_ID` beside the journal file | a ledger with a piece out or back whose status line differs from the last text shown for the session: the line as `systemMessage` (the text of `check --peek`), the text then remembered; exit 0; a started piece (planned, awaiting no word, not held) ready in a live ledger of the session: the stop is sent back, exit 2, naming it (`ready and started, not sent: P63; send it or hold it with a reason (piece --hold)`), recorded as `sent-back`; unchanged, no such piece or no ledger: nothing |
| `ask-capture` (Stop) | `transcript_path` (the user's last message, `Ledger::Transcript#last_message`), the session's ledgers' asks, the `asks.marked-not-ask` outcome rows of the session | candidate asks of that message (`lib/ledger/hooks/ask_candidates.rb`: sentences ending in `?`; sentences of three words or more opening, after an optional "please", with an imperative of a short English and French list; fenced code and `>` lines skipped; fewer than 8 characters never; a sentence that is only a poll, `remains?`, `status?`, `what remains?`, `eta?`, is no candidate and, once per message, records a `polls.typed` row): one is settled when an ask of the session's ledgers filed after the message has a quote that holds it or is held by it (folded; a quote under 8 characters only when it is the whole sentence), or when a `marked-not-ask` row of the session at or after the message has such a detail; an unsettled one sends the stop back, exit 2, listing each (eight at most) and the commands `user-ask PATH TITLE --quote WORDS` and `user-ask PATH --not-an-ask WORDS`, recorded as `sent-back` and an `asks.unfiled-held` row (detail: how many); the retry, no live ledger, no transcript, no message, no candidate: nothing (a let-through is recorded). Never writes a ledger |
| `one-list` (PreToolUse, TaskCreate\|TodoWrite) | the payload's `agent_id`, the session's ledgers | with a live ledger and no `agent_id` (the main session): deny, the reason naming `bin/ledger piece PATH new`; a payload with `agent_id` (a subagent) passes; no live ledger: pass |
| `viewer-guard` (PreToolUse, Bash) | the command words (through nice, timeout, low-priority, env, nohup, `bundle exec`, `sh -c`, `eval`, `$( )`) | deny a segment whose program is `ledger-viewer` or `ledger-waker` (any path), or `rake` with `server:start` or `server:stop`: one sentence (the user starts and stops the viewer; a session restarts it in place with `rake server:restart`). Other commands, `server:restart` and a name only mentioned pass. Reuses journal-write's word reading (Words, Launchers, Substitutions); a separate hook, as journal-write is journal-specific. Stdlib only |
| `edit-record` (PostToolUse, Edit\|Write\|NotebookEdit) | `session_id`, `tool_input.file_path` or `notebook_path` | the absolute path appended to `edits/SESSION_ID` beside the journal file, no duplicates (an edit of a path already there touches the file, its time being the session's last edit); answers nothing. Stdlib only, no bundler |
| `commit-record` (PostToolUse, Bash) | `session_id`, `cwd`, the command, `heads/SESSION_ID` and `grant_uses/SESSION_ID` beside the journal file, the live ledgers | a command naming `git` after which the repository's HEAD differs from the one last seen for it in this session (the first sight only remembers): the commits `old..new` (`git rev-list --reverse`, 7-digit ids) not held by any piece already go through `piece --commits` to the one piece whose commit word this session filed (its `led_to` edge written by an event of `session:ID`) and that holds no commit, else to the one piece awaiting commit, and the session is told so in `additionalContext`; when no one piece is meant, one line names the commits and the command that files them; silent when HEAD did not move or no live ledger of the project is there; when the command ran `git commit` and the piece the commits went to awaited commit while a standing grant (`allow`) held and named commit, the use is filed too (`allow --used commit`, `GrantFiling`) and the context line says so; it also files the push and merge uses the word-gate left for that very command (`GrantRecord`, see `word-gate`). Writes only through `bin/ledger`; never blocks (a use it cannot file is told on stderr, exit 1) |
| `word-gate` (PreToolUse, Bash) | `agent_id`, the command words (through nice, timeout, low-priority, env, `sh -c`, `$( )`; `git -C DIR`), the live ledgers of the `cwd` or `-C` directory, `git rev-list HEAD..BRANCH`, `pushes` beside the journal file | in the main session (no `agent_id`) with a live ledger: deny `git commit` unless a piece was given its commit word and holds no commit yet, and `git merge` when `HEAD..BRANCH` is not empty unless a piece was given its commit word or its merge word and holds no commit yet (the merge commit, filed by commit-record, spends it); deny `git push` unless a piece was given its push word (a `word` decision, event time) after the last push to the same remote let through for the repository, or a series with a push word is ready (every live piece it names holds a commit, no `words.series-consumed` outcome of detail `series EVENT: push` yet), the push let through writing that outcome (`TOP<TAB>REMOTE<TAB>ms` lines in `pushes`, so one word pushes each remote once; the remote is `--repo` or the first operand of the push, else `branch.B.pushRemote`, `remote.pushDefault`, `branch.B.remote`, else `origin`; a line of two fields, `TOP<TAB>ms`, counts for every remote; every push of a command is decided first, and the pushes of a command that is allowed are recorded now in one write, none when any call is denied, a second push of the command to the same remote being refused); one sentence. A call so refused is decided again by the ledger's standing grant (`allow`, `lib/ledger/hooks/grant_gate.rb`) when one holds (today is not past `until_date`) and its actions name the call; the words' refusal stays when none does, and says why the grant does not cover it when one is live: a commit passes when some piece is verified, awaits commit and holds no commit yet and `git write-tree` of the staged index is among the tree ids the gate stamped (`GateStamp`), with no option but `-q -v -s -n -e`, `--no-edit`, `--allow-empty*` and `-m`, `-F` with their value, and no path; a push when it carries none of `-f`, `--force*`, `+refspec`, no option but `-u -q -v -n`, `--dry-run`, `--no-verify`, `--progress`, `--porcelain`, no more than a remote and a branch, which are the current branch's `branch.B.remote` and the same name as its `branch.B.merge` (or none, the push remote of the branch then being its remote), and every commit of `refs/remotes/REMOTE/BRANCH..HEAD` (as the last fetch left it; a missing ref refuses) is held, by 7 characters or more, by a verified piece; a merge when it names one branch with no option but `--ff-only`, `--ff`, `--no-ff`, `--no-edit`, `--edit`, `-q`, `--no-stat`, `-v`, `--no-verify` and `-m`, and every commit of `HEAD..BRANCH` is held by a verified piece or the tree at the branch's tip is stamped. Nothing else is covered: a rebase, a reset, a branch deletion and a tag are not in the hook's words. The gate writes no ledger. A push or a merge it lets through by the grant (one naming no commit, such as a push with nothing to publish, is no use) is left, once every call of the command is allowed, in `grant_uses/SESSION_ID` beside the journal (JSON lines: the command, the ledger's address, the action, the pieces and commits, and what shows it went through: the remote-tracking ref and the HEAD commit for a push, the branch tip for a merge; the next command that leaves one replaces the file); a command with no session id is denied for that. `commit-record` files every use with `allow --used` through `bin/ledger`: those of the command it runs after, when the command is the one left (the push's ref reached the commit, the merge's tip is in HEAD; a push git refused, a merge that did not land and any other command file nothing, and the file is forgotten either way), and a commit's once it lands on the piece, when the piece awaited commit and the command ran `git commit`. A filing it cannot make is told on stderr, exit 1. A delegate, no live ledger and other commands pass |
| `skill-gate` (PreToolUse, Bash) | `agent_id`, the command words (through nice, timeout, low-priority, env, `sh -c`, `eval`, `$( )`; `ledger` or `sh bin/ledger`), the live ledgers of the `cwd`, `transcript_path`, `skill_calls/SESSION_ID` beside the journal file | in the main session (no `agent_id`) with a live ledger: deny a bin/ledger command that writes (every word but show, check --peek, status, stats, survey, match, brief, help, inbox) when the transcript holds no Skill call of `orchestration` or `threads` (a plugin-qualified name ending in `:orchestration` or `:threads` too) and no `<command-name>/orchestration</command-name>` or `/threads` entry; the transcript is scanned by lines, stopping at the first hit, and a hit is kept in `skill_calls/SESSION_ID` so later calls skip the scan; one sentence, to invoke the skill and retry. A delegate, no live ledger, a missing or unreadable transcript and any other command pass |
| `uncommitted` (Stop) | the session's edit record, `git status --porcelain`, the live ledgers' pieces | recorded files still changed in a repository whose project has a live ledger with no piece awaiting commit, none out and none with `--no-commit`: refuse once per distinct set (digest in `edits/SESSION_ID.sent`) naming them and `--awaits commit`; on the retry the stop goes through |
| `session-start` (SessionStart) | snapshot, entries | first records the session for the waker (section 8); whenever a ledger is live, the line `Ask the user to type /orchestration before anything else, unless they already did in this session: ledger writes are refused until they do.` first, whatever the source (a cleared session has lost the skill too); pending entries with the steps (every source); for `source` in startup, resume, compact also the resume view (U5) |
| `stamp` (Stop) | the payload's `session_id` | the turn's end upserted in `session_stops` through the `sqlite3` program (`LEDGER_SQLITE` overrides `/usr/local/bin/sqlite3`), the id checked to be bare before it enters the SQL; no journal or no table: nothing. Stdlib only, no bundler |
| `titled-codes` (Stop) | the session's transcript (`Ledger::LastReply`: the text blocks of the main thread after the last record of the user's, tool calls and thinking left out), the live ledgers' items | a code of an item of a live ledger of the session (G P O U Z, and D X F by the head of their text; an N has no title and is never read) that stands in the reply without its title: refuse once (exit 2) listing each bare code with its title, `ledger code-false-positive PATH CODE WHY` named for a wrong refusal, each code recorded as a `replies.code-untitled` outcome (ref the code, detail the title) and the verdict as a `hook` row. The title is in the sentence of the code (a sentence ends at `. `, `! `, `? ` or a line break) or in brackets right after it, when the whole title, its first three words or any four consecutive words of it stand there, case and spacing folded; shorter fragments are too common to prove it. A code in a code span or a fenced block, a number naming no item and a code of no live ledger are not read; with several ledgers the code is read in each, and one ledger's title is enough. One bare occurrence among titled ones refuses. No transcript, no ledger or no reply: nothing. On the retry the stop goes through |

Every PreToolUse deny above is recorded as a `refusal` under the hook's
name, and every Stop hook's verdict but `stamp`'s as a `hook` row, in
`outcomes` (section 1); the record never changes a hook's answer.

**The resume view (U5).** One `additionalContext` text, at most 10 000
characters across the session's ledgers, the budget shared equally
among them; the inbox part is outside the budget (the user's words are
never cut). Per ledger, every line as `show` prints it:

1. `Ledger ADDRESS — bin/ledger show ADDRESS for the whole`
2. the status line;
3. every Goal block, verbatim;
4. Constraints, verbatim;
5. Open: each question's line;
6. Ready, unsent: each unsent piece's line, its age appended, `(3 h)`;
7. In flight: each blocked, back, out, planned, deferred piece's line
   (a deferred one ends `— until: CONDITION`), `(ready)` or `(stalled)`
   appended where derived.

Over budget, the view drops from the end: pieces in flight, then
questions, each replaced by `… N more: bin/ledger show ADDRESS`. When
the goal blocks and constraints alone exceed it, the latest Goal block
stays whole and the constraints become their ids with the same
pointer: the quote is never cut mid-word. *Decision*: the order and the
fallback.

**The skill's SKILL.md (U7)** says, under The ledger, that the ledger is
the task list: a session does not keep a second one in TaskCreate or
TodoWrite.

## 8. The waker

The user's answer to O21 and the decisions since (the goal's ledger):
an entry the user wrote in the viewer reaches a session at its next
Stop or start; `bin/ledger-waker` rings a session that sits idle.

**The record.** `session-start` records the session's id, its
messaging socket's path (`CLAUDE_CODE_MESSAGING_SOCKET`; the token,
`CLAUDE_CODE_MESSAGING_TOKEN`, is never read), its directory, and the
live ledgers of that directory (the session's ledgers, section 7),
which replace what it had; a directory without a ledger records
nothing. A write that commits (`Write`, with `CLAUDE_CODE_SESSION_ID`
set; never a dry run or a refusal) records the session too: the row
upserted (socket as above, `cwd` the ledger's place without a trailing
`/.claude`) and the ledger added to its links, the others kept, so a
ledger opened after the session started is found by the waker. That
record is outside the event's rows, so undo and restore never take it
back, and an error writing it is swallowed after the commit. `stamp` (Stop) records each turn's end. Registering both is
the user's (README, The waker).

**The switch.** `ledger waker PATH on|off` and the switch in the
ledger page's head (`POST /l/ID/waker`, the page's token and Origin
checked as a send's) write `ledgers.waker` in one `waker` event. Off
by default.

**A pass**, once a minute (`lib/ledger/waker/pass.rb`):

1. the ledgers on, live, with an entry pending (an entry and nothing
   else: a stalled piece is no entry, so a stall never wakes);
2. per ledger, its most recent session (`session_ledgers`): the one
   with the latest of its start (`sessions.at`) and its last stop, the
   greatest session id on a tie; an older session is never woken for
   that ledger, and a recent one that is not idle makes the ledger
   wait. A session that is the most recent of several ledgers is taken
   once;
3. a session whose last stop is older than the idle minutes (10,
   `LEDGER_WAKER_IDLE_MINUTES`) and with no wake since that stop; a
   session never stamped is left;
4. its ledgers within the budget: fewer than 2 wakes in the hour
   before and 8 in the day before, per ledger;
5. `claude agents --json --all` (once a pass): listed `status` idle
   (interactive) is a live process, so the socket and never a resume
   (a socket that refuses is the wake `failed: …`); listed `state`
   done (a background session, whose process exits after its turn) or
   not listed is a resume; any other state (busy, blocked, failed) is
   left;
6. one line naming the ledgers kept, `ledger: an entry from the user
   waits on A, B; run ledger inbox A, ledger inbox B`, and a `wakes`
   row per ledger: time, `socket` or `resume`, outcome (`posted`,
   `resumed`, `copied ID`, `failed: WHY`).

**The socket.** One connection, the line, a newline, closed; nothing
is answered. No auth line: on 2.1.329 the session's debug log says
the auth line is optional on this host, and a line sent without it
started a turn. A socket is written only for a session listed live:
the file of one that exited may by then be another process's.

**The resume.** `claude --resume ID --bg LINE` in the session's
directory, no other flag: on 2.1.329 that continues the session
under its id ("note: woke session ID with its saved options"), while
any flag starts a copy under a new id. A copy (the backgrounded
short id not the session's) is recorded `copied NEW_ID`, and the
session's record moves to the copy's id, its ledgers following by the
cascade; its stop is not carried, so the copy is idle once its own
stamp says so.

**The format guard.** `config/doorbell.json` records the line format
(`line`, its `TEXT` placeholder the doorbell), the Claude Code
version it was established on (`claude_version`, 2.1.329, on
2026-11-21), `auth: none`, and the facts measured then. At start the
waker compares `claude --version` with it and refuses (exit 2),
naming both and `--probe`; it starts no scratch session.
`bin/ledger-waker --probe` re-runs the probe: an interactive scratch
session (`--session-id` a fresh uuid, `--setting-sources local`,
settings of its own: a SessionStart hook writing the socket path, a
Stop hook stamping, `crossSessionInbound: accept`) under a tmux
server of its own in `~/.cache/ledger-waker-probe`; the line sent;
a second turn's end proves it; the record rewritten. The directory
must be trusted: `~/.claude.json` is read (that entry alone, for the
directory or one above it), and an untrusted one, or the trust dialog
on the scratch screen, is a refusal naming the step; the probe never
answers the dialog.

*Decisions* (reviewable): the stop kept last-only per session; the
session's `cwd` kept for the resume; the doorbell for several
ledgers as one line, addresses then commands comma-separated; a
failed post counted in the budget like a wake.

## 9. Where things live

The gate is `bundle exec rake` at the repository's root (the minitest
suite, then the house rubocop rules), with `LEDGER_JOURNAL` at a file in
a temporary directory per test.

| Area | Files |
|---|---|
| journal, write path | `lib/ledger.rb` (the `Ledger::Error` family), `lib/ledger/journal.rb`, `migrations/` (001 to 021, one file each, section 1), `snapshot.rb`, `write.rb` |
| a piece's brief | `lib/ledger/commands/brief.rb`, `piece_brief.rb`, `piece_facts.rb`, `text/paths.rb` |
| the user's words | `lib/ledger/transcript.rb` (the session's transcript), `asked_since.rb`, `commands/heard.rb`, `text/fold.rb`, the carried word (`carried.rb`, `carried/*.rb`, `commands/word_carried.rb`) |
| text rules | `lib/ledger/text/{title,picker,awaits,risk,options}.rb`, pure functions; `text/announce.rb` parses an ANNOUNCE block, refusing with a sentence |
| stats | `lib/ledger/stats.rb`, `stats/{track,in_force,assessments}.rb`, `commands/stats_assessed.rb` (the section `by assessment`) |
| render | `lib/ledger/render/markdown.rb` (`show`), `render/json.rb` and `read.rb` (JSON v1) |
| derived states, checks | `lib/ledger/derive.rb`, `lib/ledger/checks/*.rb` |
| commands | `lib/ledger/cli.rb`, `lib/ledger/commands/*.rb`, `bin/ledger` |
| gate stamp, pre-commit hook | `lib/ledger/gate_stamp.rb`, `lib/ledger/githook.rb`, `commands/{gate_stamp,githook}.rb`, `rakelib/stamp.rake` (the default task's first and last step) |
| history, inbox, pictures | `lib/ledger/history.rb`, `inbox.rb`, `pictures.rb` |
| hooks | `lib/ledger/hooks/*.rb`, registered by the orchestration skill (SKILL.md's front matter, `hooks.json`) |
| viewer | `lib/ledger_viewer/`, `views/`, `public/`, `config.ru`, `bin/ledger-viewer`; it reads `Ledger::Read` and writes through `Ledger::Inbox.append` and `Ledger::Waker.switch` |
| waker | `lib/ledger/waker.rb`, `lib/ledger/waker/*.rb`, `bin/ledger-waker`, `config/doorbell.json`, `lib/ledger/hooks/{sessions,stamp}.rb`, `lib/ledger/commands/waker.rb` |

The viewer lists every live ledger of the journal. Its pictures are
served from `pictures` at `/m/ID/NAME[/path]`, its sign-in state (users,
invitations, passkeys, keys) is sesam's `SequelStore` in the same file
(`Sesam.migrate` runs first). A page draws a piece or a decision back to the user's
words from the `links` of JSON v1 (`lib/ledger_viewer/links_graph.rb`,
`views/ledger/links.erb`).

Settled objections, kept as decided:

- `edit P<n> --text` and `piece P<n> --what` would write one column two
  ways: `edit` refuses a P id.
- `piece --by X<n>` and `ask --by P<n>` give one flag word two meanings
  (the decision behind a piece; the piece preparing a question).
- Stop runs separate hooks, so one Ruby start each; one `hook stop` word
  running them in turn would cost one, at the price of the separate hook
  names.

Decisions of the build, reviewable: the `LEDGER_JOURNAL` name; the
address is the path spelling of a ledger file; `beat` and counters outside the
events; `case-rated`; `journal-write`; the resume view's order and
fallback; `--no-picture` stored; event times in milliseconds, as sesam
keeps its own; questions kept after an answer; `pictures` outside
`event_rows`; the viewer's 2 s wait and 503; `decide`, `answer` and
`word` print their `X<n>` first; the launcher's bare start for the
hooks that need no bundle; the tool found by PATH, its hooks a no-op without
it.

Behaviours that follow from the design:

- `undo` reverts an event; `restore` takes `--to E<n>`.
- An undone `piece new` does not give its id back.
- `verified_by` and the claim are in the JSON and the events, not in the
  Markdown.
- The status line names stalled pieces, `stalled:`.

## 10. Borrowed from

The upgrade codes above come from a survey of agent trackers made on
2026-11-20. What was built from it, by source:

- **Claude Code hooks** (https://code.claude.com/docs/en/hooks): the
  SessionStart payload's `source` and its `additionalContext` of at
  most 10 000 characters carry the resume view (U5,
  `lib/ledger/hooks/session_start.rb`,
  `lib/ledger/hooks/resume_view.rb`); its Task
  tools are why the skill names the ledger as the task list (U7).
- **Beads** (https://github.com/gastownhall/beads,
  https://pkg.go.dev/github.com/steveyegge/beads): `bd ready` as the
  derived *ready* state (U2, `Ledger::Derive#ready?`); `bd update
  --claim` as the claim of a piece sent out (U12, `pieces.claimed_by`);
  `bd prime`, re-injecting the workflow after compaction, as the resume
  view (U5).
- **Task Master** (https://github.com/eyaltoledano/claude-task-master,
  https://docs.task-master.dev/capabilities/task-structure): the next
  task is one whose dependencies are satisfied, as a planned piece is
  ready once its `after` pieces are settled (U2).
- **Spec Kit** (https://github.com/github/spec-kit), **HumanLayer**
  (https://github.com/humanlayer/humanlayer) and Claude Code's
  cross-session messaging
  (https://code.claude.com/docs/en/cross-session-messaging): surveyed;
  nothing of theirs is built.

The rest is attributed by the survey's own comparisons, not by a
lineage the trackers' authors claim:

- U1, the event log (section 2), and U11, `verified_by`: closest to
  taskops (events.jsonl as truth, a verifier's pass).
- U14, stalled (section 3): closest to Gas Town's Witness for stuck
  agents.
- U16, `piece_criteria` (schema only): closest to Backlog.md's
  acceptance criteria.
- U3, sequential ids; U4, JSON v1 (section 6); U10, `piece_briefs`
  (schema only): own design, no source.
