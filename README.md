# ledger

The orchestration skill's ledger as a command: one SQLite journal that
holds every ledger of the machine and its history, the hooks that keep a
session to it, and a local viewer where the user answers.

## At a glance

A session writes its ledger only through `bin/ledger`; the gates
(the PreToolUse hooks) read the journal and never write a ledger, and the
record hooks file what landed, through `bin/ledger` (commit-record: the
commits a piece landed, and the uses of a standing grant), besides writing
the waker's session tables and the small files beside the journal
(`pushes`, `heads`, `edits`, `grant_uses`); the viewer writes the user's
entries and the waker's switch.
`bin/ledger-waker` rings an idle session when an entry of the user's
waits. `docs/journal.md` is the design note: the schema, the write
path, the derived states, the command contract, the check rules, the
hooks, the waker.

```text
 ┌───────────────────┐  ledger WORD PATH  ┌────────────────────────────┐
 │ session           ├───────────────────▸│ journal (SQLite, Sequel)   │
 └─────────┬─────────┘                    │ ledgers, items, events,    │
           │ Bash, Agent, Stop,           │ inbox entries, pictures,   │
           │ SessionStart                 │ sesam's sign-in tables     │
           ▼                              └──────┬───────────────┬──┬──┘
 ┌───────────────────┐  reads; writes sessions   │               │  │
 │ ledger hook NAME  │◂──────────────────────────┘               │  │
 └───────────────────┘                                           │  │
 ┌───────────────────┐  reads; writes entries, the switch        │  │
 │ bin/ledger-viewer │◂──────────────────────────────────────────┘  │
 └───────────────────┘                                              │
 ┌───────────────────┐  reads; writes wakes, moves sessions         │
 │ bin/ledger-waker  │◂─────────────────────────────────────────────┘
 └───────────────────┘
```

## Reaching it

Sessions and hooks call it as `ledger` on PATH; on this host that is a
relative symlink, `~/bin/ledger -> ../Repos/ledger/bin/ledger`, which
the launcher follows to find its checkout. The orchestration skill's
hooks run `command -v ledger >/dev/null 2>&1 || exit 0; exec ledger
hook NAME`, so a session without the tool runs no hook.

`bin/ledger` is a POSIX sh launcher: it runs the interpreter
`$LEDGER_RUBY` names, else `/usr/local/bin/ruby` when executable, else
`ruby` on the path, under the checkout's bundle. The hooks run from the
Linux-compat side, where a bare `ruby` is another build without the
bundle's SQLite gem, so the absolute path is how they reach the native
one; `$LEDGER_RUBY` overrides it. The heartbeat and `journal-write`
hooks read no journal and start without the bundle (a bare start is
0.03 to 0.06 s against 0.2 s with Sequel loaded, measured 2026-11-20),
since they run around every Bash call. A launcher failure exits 1,
never 2, which would block the session.

`rake check` checks the gems, the configuration, the external tools and
the addresses; `rake help` lists every task.

A session is recorded for the waker at session-start and at each `bin/ledger`
write that commits made with `CLAUDE_CODE_SESSION_ID` set (a write adds its
ledger to the session's links, never taking others away).

`rake check:waker` (also run by `rake check`) reports, as `ok` or `warn` and
never blocking, whether the waker can wake a session here: a
`bin/ledger-waker` of this checkout running while a live ledger has the
waker on; a `sessions` row in each such ledger's directory, and one for
the session of the newest `session_stops` row (a session after `/clear`
has none); `claude --version` equal to `config/doorbell.json`; and the
hooks and `crossSessionInbound` of `rake waker:install` in the settings
(`SETTINGS=PATH`). With no ledger on, the process and sessions lines are
skipped.

## The commands

`bin/ledger WORD …` is the one entry point (`lib/ledger/cli.rb`,
one class per word in `lib/ledger/commands/`); `docs/journal.md`
holds the contract word by word: flags, output, refusals. `ledger help`
(also `ledger`, `--help`, `-h`) lists the words by section with their
summaries, and `ledger help WORD` (or `ledger WORD --help`) a word's
options, each described; help exits 0. Exit status: 0
done, 1 a check that fails or a wait that timed out, 2 a refusal or a
usage error, with nothing written. PATH is a ledger's address, the path
its file would have (`.claude/LEDGER.md`, `LEDGER-name.md`), resolved
against the current directory and never touched on disk.

`new` writes the ledger with the goal quoted under its `Title:`,
`In short:` and optional `Context:` lines (the session's words: a quote
alone reads as nothing to someone coming to it cold) and a placeholder
criterion D1, which `criterion PATH D1 --text` replaces; it refuses an
address a live ledger holds. `--goal`, `--title` (a phrase in words, at
most 60 characters, not a list of ids) and `--short` (the goal in one
sentence) are required and refused empty; `--context POINTERS` is
optional; `--date` is `YYYY-MM-DD`, today by default, and refused in any
other form. `goal` appends a revised Goal block the
same way (`--quote` for `--goal`, the other flags as `new`'s) and refuses a quote of fewer than 4 words, a go-ahead that
belongs under Decisions (`goal-revision`; `goal-titled` checks the
title). Each Goal block has an id, `G1` for the first, the next number
for each revision, printed in its label (`Goal G2 (2026-11-21, revised,
verbatim):`). A block stays active until `goal PATH G<n> --done
EVIDENCE` marks it done (a `Done: EVIDENCE` line under its In short);
`goal PATH G<n> --undone` makes it active again. Both refuse an unknown
`G<n>`, and `--done` refuses empty evidence, a block already done, and
`--quote`; `--undone` refuses a block not done. `check [--final] [--peek] [--fix-hints] [--json] PATH` prints each
rule's verdict, then the status line, which counts a heartbeat unless
`--peek` makes the call a read; it verifies what the schema cannot (the
rules are listed in `docs/journal.md`, section 5): titles and details, codes from
elsewhere (a W1 not named in words or pointed to), links, awaited words,
the picker grammar, rated cases, a verified piece's `--verified-by`, the
`--final` rules. The schema refuses the rest before a check could see
it: a piece that is neither kept (with its reason) nor routed with model
and effort (and, where its brief names skills, those too, `sonnet,
effort: medium, skills: c`, so a resumed session briefs it the same
way) or else `peer: SESSION` for a piece another Claude session does; a
verified piece without evidence; an empty `done when:`.
`status` prints the heartbeat line, which ends (before
`done: propose close`) with the ledger's last write, `written HH:MM`
(`written YYYY-MM-DD HH:MM` when it is not today), and, when the session
has worked on past that write by more than 20 minutes (`Ledger::Freshness`:
the newest of its edit record's last change and the delegate calls seen
for it), `stale since HH:MM`, HH:MM being that write; `check` prints the
same, a write's own closing line carries neither; both end with `viewer
down` when the viewer does not answer its health URL (below); `status` also names the
open questions (`waiting on you: O1, O2`) and each deferred piece
with what it waits on (`deferred: P6 (three closures)`); `check
--final` refuses a finish with pieces still out or deferred, or a
criterion unmarked; `close PATH [--take N<n>,…]` leaves
the ledger's row in the journal marked closed, out of every hook's and
the viewer's sight, and refuses while a viewer entry is pending; a
close done first prints an after-action block, `after action:` with
the returns and their causes, the pieces blocked or stalled out over an
hour, the time each question took to answer and the decisions by me,
read from the ledger's events with the numbers `stats` counts.
`close PATH --abandon` closes a ledger unfinished, `--final` not
required: in the same event every piece planned, out, back or blocked
is dropped, awaiting no word after, and every open question closed by
a decision by user `abandoned with the ledger`, the history kept; a pending entry still
refuses it, and it ends `abandoned: ADDRESS (L<id>)`. Nothing undoes a
close. It checks shape, not truth: a paraphrased goal in quote marks
passes.

`user-ask` keeps the user's asks, `U<n>` (the word is the noun's own:
`ask` is the questions'). `user-ask PATH TITLE --quote TEXT [--under
P<n>|O<n>|G<n>] [--new]` files one, titled in the user's words, its
quote the message it came from (warned of when no message of the
user's holds it; `--said-in WHERE` says where it was said), under the
item named or under none (the page then hangs it under the first goal);
a title that reads as an earlier ask's, folded and without punctuation,
is refused with a pointer to that ask (`ask-repeat`) unless `--new`
files it again, recording the earlier one in `repeat_of`. `user-ask PATH
U<n>` then moves it, one flag at a time: `--answer TEXT` files the
answer (an ask asked), `--read` (an ask answered) marks it read and
takes the user's word for it from the viewer's read entry (`--take
N<n>`, an entry on that ask that no session took) or from their explicit
word (`--word QUOTE`, found in a message of theirs in this session's
transcript, else refused; no transcript found is a warning, as for every
word): the session's own say-so reads nothing; `--acted` (answered or
read) says the answer was acted on; `--by U<m>` says another ask
replaced it, which stays, shown as superseded. The states are asked,
answered, read, acted on and superseded; a move out of the wrong state
is refused. Each change records an `asks.EVENT` row of kind `threads`
in the journal it wrote (`captured`, `answered`, `read-page`,
`read-word` with the milliseconds since the answer in its detail,
`acted-on`, `superseded`, and `matched-repeat` when a repeat was
refused, `unfiled-held` and `marked-not-ask`, below); its ref is the item
the ask sits under when a piece or a question. `show` lists the open asks (asked, or answered and not read)
under their item as `  - U3 title — state`, those under none in an
`Asks:` block, and its JSON carries every ask under `asks`; `show PATH
U<n>` prints one. The codes check knows `U` as one of a ledger's own
kinds.

`user-ask PATH --not-an-ask QUOTE` says a sentence of the user's last
message is no ask (a question put to no one, a thing said in passing). It
writes no ledger and no event: it records an `asks.marked-not-ask` row (the
quote its detail, the session's) in the journal, and warns, as for any quote,
when no message of the user's holds the quote. The `ask-capture` hook reads
these marks (below).

Every item is a thread of the work and carries its place in the tree
(migration 033; docs/journal.md, section 1): `--parent CODE`, `--next
TEXT` and `--return TEXT` on `piece` (`new` or `P<n>`), `ask` (a new
question, or `ask PATH O<n>`), `noticed` (new, or `edit PATH Z<n>`),
`goal` (a new block, or `goal PATH G<n>`) and, for the last two,
`user-ask` (new, or `user-ask PATH U<n>`). `--parent` names the `G<n>`,
`P<n>` or `O<n>` the item sits under (`none` takes it off); an ask's
parent stays the item it was filed under (`--under`). `--next` is the
step to take next and `--return` the point to come back to; an empty
value clears either. Refused: a parent that is no item of this ledger
(another ledger's codes too), the item itself or one below it (a loop),
a piece dropped or obsolete, and, for a goal, piece or question, a
parent with no next step to come back to (`give P4 a next step first:
--next`; its `--next`, else a piece's doing line or plan; a noticed line
or an ask is filed in passing and is not gated). Every write of an item,
or of a row hanging from it, sets the time it was last touched. A parent
given or changed records `threads.opened` or `threads.re-parented` in the
journal the command wrote (none for a dry run, or for the parent the item
has already). Every write that commits also records the life of the
threads it changed, in that journal (`Ledger::ThreadsLife`, none for a
dry run or inside a caller's transaction): `threads.parked` for a piece
that entered `deferred`; `threads.resumed-trigger` for one that left it
with its trigger picked by that write, else `threads.resumed-return-point`
when the write also took its return point, else `threads.resumed-by-hand`;
`threads.done` for a piece verified or kept, a goal marked done or a
question closed; `threads.dropped` for a piece dropped or obsolete. A
return point is `return-points.taken` when its item is written, the point
unchanged, after a child of it ended (detail `after P7`), and
`return-points.ignored`, once for each, when the next write finds a child
ended a day ago and the item still unwritten since. `threads.merged` does
not exist: no command merges two threads. `show PATH ID` prints `parent:`, `next-step:`,
`return-point:`, `last-touched:` and the items below it under `children:`,
two spaces a level; its JSON carries them as the item's `tree`, and the
ledger's own JSON lists every item's fields under `tree`.

`merge PATH CODE --into CODE` folds a thread into another of the same
ledger, a piece into a piece or a question into a question, in one write:
the items under it (`--parent` edges) and the asks filed under it move
under the target; a piece ends obsolete, obsoleted by the target (the
pieces that waited after it wait after the target, the questions it built
are built by the target, its awaited words are dropped), a question is
closed as answered by a decision by me (`O<n>: merged into O<m>`). It
records `threads.merged` (ref the merged item, detail `into CODE`) once the
write is committed, none for a dry run. Refused, nothing written: a code
that is no piece or question of this ledger (a merge never crosses
ledgers), the item into itself, into one of its own descendants (rule
`tree-loop`), a piece and a question together, an item that is done (a
piece verified, dropped, obsolete or out, a question answered), and a
target that is verified, dropped, obsolete or answered. `undo` takes the
whole merge back.

`not-a-thread PATH CODE [--why WORDS] [--quote TEXT]` says an item taken
for a thread is none, in one write: a planned (or blocked, or deferred)
piece is dropped, a noticed line `Z<n>` retired. The
correction is a decision by me, `CODE is not a thread[: WHY][. The user
said: "QUOTE"]`; `--quote` is checked against the transcript as any quote
is (`--said-in WHERE` says where it was said otherwise). It records
`threads.not-a-thread` (ref the item when a piece, detail `--why`) once
the write is committed. Refused: any item but P and Z (an ask `U<n>` stays in the
user's words: the refusal points to `user-ask PATH U<n> --by U<m>`, to
`--acted`, and to `user-ask PATH --not-an-ask QUOTE` for a message that
was no ask); a piece out,
back, verified, kept, dropped or obsolete; a noticed line already out of
the live list.

A ledger sits among the others (migration 035, `ledger_relations`,
docs/journal.md, section 1): it may be a subproject of one live ledger,
or of one of that ledger's goals, and related to others. A second ledger
for the user's work is either unrelated to the first or a subproject of
it, and the session asks which. `new PATH ... --under LEDGER[:G<n>]` makes
the new ledger a subproject at once; `under PATH [LEDGER[:G<n>]|none]
[--related LEDGER]... [--unrelated LEDGER]...` sets, changes or clears a
live ledger's parent (`none` clears it) and makes or removes its related
links, in one event that `undo` takes back. LEDGER is the address of a
live ledger or `L<id>` (a ledger of the journal, live or closed, as
`show` takes); the goal is a Goal block of the parent, `G<n>`. A ledger
has one parent; a related link is symmetric, set once from either end and
removed from the end that set it (the refusal names the command to run
there). Refused: a ledger under or related to itself, a loop (the parent
sits under this ledger already), a closed ledger, a parent goal that is
done or not there, a ledger that does not exist, `none` for a ledger with no
parent, and `under` with nothing to do. `show PATH` names them under its
header (`under: L3 ADDRESS G2 "Title"`, `related: L4 ADDRESS, ...`); the
JSON ledger header and each entry of the index carry `parent` (a link or
null), `related` and `children` (lists of links `{id, address, closed,
goal, goal_title, goal_done}`); `check` says `parent-closed` (a warning,
never a failure) for a live ledger whose parent has closed since. Purging
a ledger removes the links that point at it.

The export names the tree: each goal, piece, question, ask and noticed
line (`noticed_items`) carries `parent`, the id it sits under or null.
`show PATH --json --since WHEN` (a time, `YYYY-MM-DD[ HH:MM]`, or `seen`)
adds `moved_since` (docs/journal.md, section 6): what moved in the
ledger after WHEN, read from the events and not from `touched_at`, each
item once with its code, title and one phrase, in `for_you` (a question
asked, an ask answered, a trigger fired, a piece put to the user's word,
each still owed) or `moved` (everything else). The ledger header's
`seen_at` is the user's last mark of the ledger as seen.

A parked piece carries the trigger that says when to take it up
(`--trigger SPEC`, on the same commands; a piece only, others are
refused; an empty value clears it; docs/journal.md, section 1, The
trigger). One of: `state P<n> STATE` (that piece reaches the status, `O<n>
answered` for a question; `state LEDGER:P<n> STATE` a piece or question of
another ledger, LEDGER its address or `L<id>`), `ledger LEDGER closed`
(that other ledger closes, by address or `L<id>`; a ledger other than this
one), `peer SESSION` (that session writes in this
ledger), `session PLACE` (a session other than the one that armed it is
seen in that directory or under it), `commit` (a commit is recorded on any
piece) and `date YYYY-MM-DD` (that day, local midnight, a day to come).
A ledger that does not exist, or a closed one, is refused, and the trigger
is kept with the ledger as `L<id>`, so that it does not follow an address.
Anything else is refused with that list; a wording of the user's own word
(`when you say push`) is refused too, since that thread is not parked but
waiting on you, which `piece --awaits WORD` says; a state the watched item
is already in is refused. Whether it has fired is derived at every read from
the journal and never stored or written by a hook: *armed* until the event
has happened after the arming while the piece is parked, then *fired*,
*picked* once the piece leaves `deferred`, *folded* when it fired more than a
day ago and nobody picked it. `show ID` prints `trigger: TEXT (STATE TIME)`;
the JSON `tree` row carries `trigger: {spec, state, armed_at, fired_at,
picked_at}`; the status line says `· 1 trigger fired: P7` while a fired
trigger waits to be picked, then no more once picked or folded; the threads
page marks the parked piece `trigger armed: commit` or `trigger fired: ...`
(Outline, Focus, Board, the Map's box, a row of its card). The journal gets
`triggers.armed` from the arming command, and `triggers.fired`,
`.picked`, `.folded` from the first command that reads that stage (once for
each arming; not by a dry run, nor by the viewer).

**The thread rules.** Four check rules flag the tree on itself (the
design's T5 and T7; `ThreadFlags`), each a `warn` line that never fails:
not a plain `check`, not `check --final` (a finish does not wait for a
split or a drop, and closing the ledger settles them), not a write. A
flag only says; nothing is dropped, split or closed by it. They are
derived at each read from the rows and the clock, never stored, and none
is raised on a closed ledger. `unopened-untouched`: a live noticed line
(`Z<n>`) or a planned piece whose last write is 14 days old or more,
listed for a drop, or to open. `side-goals`: a goal with more than three
live side goals, a side goal being a Goal block that sits under it (`goal
PATH G<n> --parent G<m>`; a later block of the same goal is its revision,
not a side goal), to split into its own root or close. `thread-untouched`:
a goal, piece or question untouched for 7 days or more with a live thread
directly under it by a parent edge (a goal not done, a piece not verified,
kept, dropped or obsolete, an open question, a live noticed line; an ask
is no thread), to split or close. `duplicate-goal`: another live ledger at
the same place whose goal (its latest Goal block under no other goal) has
the same title, or the same quote, once case, punctuation and spacing are
set aside; both ledgers are flagged, each on its goal. `status` says `· 2
flagged: G1, Z3` (each item once); `show PATH ID` prints a `flagged: RULE,
WHAT TO DO` line for each flag the item carries, and `show PATH` ends with
`flagged: Z3 unopened-untouched, ...`; the JSON `tree` row carries `flags:
[{rule, text}]`. A command that prints the status line (`status`, `check`,
the writes) records `threads.flagged` once for each item, rule and local
day (ref the item, detail `RULE DAY`; a `G` or `Z` ref, which the column
does not take, is kept in the detail as `ref G1; RULE DAY`), not for a dry
run, nor from the viewer. The threads page marks a flagged item with a
dotted badge in words (`flagged: untouched, drop?`) in the Outline, Board,
Focus and the Map's box, a `Flagged` row in its card, and lists every flag
above the views with its code and what to do.

`survey [DIR] [--peer NAME]` is the read for a session with no goal: the
live ledgers at DIR (the current directory) or under it with their status
lines and pending entries, and with `--peer` the pieces routed `peer: NAME`
in any live ledger; it writes nothing and counts no heartbeat.

`match PATH [TEXT...] [--json]` says whether a message typed in the session
at PATH looks like a thread of another place (TEXT, else standard input).
The message's significant words (English and French stop words and words
under three letters dropped, accents folded, plural `s` dropped) are
counted against the words of each live item of every live ledger: its title,
its next step and the title of the goal above it. A thread of another place
is named, `this looks like PLACE's thread CODE (TITLE)`, only when it shares
at least 2 words, beats the best item at PATH's own place by at least 1 and
is not tied with a thread of a third place; otherwise nothing is printed. It
writes no ledger; a line printed is recorded as the outcome
`threads.wrong-session-matched`. The skill gate lets it pass.

`show PATH` prints the whole ledger as Markdown (PATH an address or
`L<id>`, which reaches a closed one, its last line `closed: TIME` or
`abandoned: TIME`); `show PATH ID` prints
one item's fields (a piece, question, criterion, fact, constraint,
decision `X<n>` with its links, or a noticed line `Z<n>`), one `key:
value` per line, an unknown id exiting 2; the facts and noticed lines
that are done or retired are left out of `show`, `status`, the checks and
the viewer, and `show PATH --all` keeps them, each marked `[done E<n>]`
or `[retired E<n>: WHY]`. `brief PATH P<n>` prints, as one JSON object and
writing nothing, what a brief for the piece is built from: the piece
(id, title, what, done when, route), the Goal blocks not done, every
constraint with its quote and where, the facts whose pointer names a
path the piece names or that are linked to it, the question it builds
with its answer, and the decisions by user that led to it; an unknown
piece exits 2. `stats [PATH]` prints the
pieces per route (model and effort, each peer, kept) over every ledger,
live and closed, or one (`L<id>` reaches a closed one): pieces, the
pieces ready and unsent now, the returns by cause; then, once a dispatch was announced, a
section `by assessment`, one table by highest axis and one by model:
the dispatches, the pieces first dispatched there, those of them
verified with no return, and each return by cause, laid on the piece's
last dispatch before it; then the outcomes recorded (refusals by
writer words and hooks, flags on and off, Stop hooks' verdicts, and the
`practice` rows `close-summary` and `status-label`) counted
by kind and rule, overall and per ledger (the kind `threads` too, the events of the threads mechanisms, rule `MECHANISM.EVENT`; `threads-report` reads them); and over every ledger a last
line `closed ledgers: N finished, M abandoned`; it writes nothing. `threads-report [PATH] [--since DATE] [--baseline FILE] [--json]` prints, per mechanism of the threads design over a window, the events fired, those counted as acted on, and the measure the mechanism targets beside the baseline's (`not measured yet` where the window's cannot be computed); the baseline is the table file named by `--baseline FILE` or the environment variable `LEDGER_THREADS_BASELINE`, else the baseline column says `no baseline given`; it writes nothing. `--json` on `check`,
`status`, `show`, `survey`, `match` and `stats` prints JSON v1: one object whose first key
is `"schema": 1`, which the viewer and any other reader take and refuse
in any other number. `check --fix-hints` prints, after each FAIL line, one indented
`  hint: …` line naming the form expected and the command that fixes it.

Links between items sit on the line they belong to: `— after: P3, P5`
on a piece (it waits for those), `— for: D2` (the criteria it serves),
`— by: P28` on a question (the piece that answers or draws it). They
are rows, not text, so a link to nothing cannot be written. `check`
fails a loop through `after`, a piece `out`, `back` or `verified` before
what it waits for is verified or kept, or one waiting for a dropped
piece (`pieces-order`), and a criterion marked met while a piece serving
it is planned, out, back, deferred or blocked (`criteria-pieces`).
Decisions have ids `X<n>` and edges of their own: `answer` writes `X
answers O<n>`, `ask --replaces` and `decide --replaces` the replaced item,
`decide --rests-on F2,C3 --led-to P4,O5` the facts and constraints it
rests on and what it led to, `piece --by X<n>` the decision that led to
a piece. A question once answered keeps its row, so the edge has a
target. The viewer draws the graph of a piece or a decision back to the
user's words.

Every item has a writer, and no ledger is edited by hand. `piece
PATH new|P<n>` adds a piece with the next free id or changes one
(`--title`, `--what` for the detail, `--context TEXT` (plain words on
where the piece sits, what is seen today and why, shown first on its
card and right after the title on its line as `— context: TEXT`; `''`
clears it; a piece written before it has none), `--status`, `--route`,
`--done-when`, `--evidence`, `--after`, `--for`, `--by`, `--verified-by`,
`--cause`, `--awaits WORDS` (the user's words it cannot move without, comma-joined: start, commit, deploy, push, merge or `other (what)`, any other refused), `--problem`, `--risk "N/10 — what is at stake"` and `--plan` (a piece that awaits a word is refused without a problem and a risk rated 0 to 10), `--scope "WORD = what it authorises | …"` (refused for a word the piece does not await), `--no-picture WHY`, `--picture-pending WHY`, `--picture-holds WHY`, `--no-commit WHY`, `--hold WHY`, `--doing STEP` (the step the session itself is working a piece at, on one that is out, back, or verified and not yet committed; shown as `— doing: STEP` and `doing: P3 (STEP)` in the status line; `''` clears it, any change of status does, and so does a commit landing on a verified piece; a piece in any other state refuses it), `--announce FILE`, `--status back --handback`, `--builds O<n>`,
`--status obsolete --obsoleted-by P<n>`, `--uncommits SHA[,SHA...]` (takes commits it holds off it again, refused for one it does not hold, undoable; a piece left with none has its commit word unspent again), `--commits SHA[,SHA...]` (appends the commits that landed it, then prints `now ready: P63` after the status line when that frees started pieces), `--[no-]irreversible` (its step cannot be taken back: 3 more on the step risk of each word it awaits, `— irreversible` on its line), `--gate "NAME: STATE (DETAIL)"` (a gate's state, queued, running, passed or failed, one per name, a later state replacing it: `— gates: unit failed (2 failures)`), `--report FILE` (a helper's report, its status line and up to 12 lines, alone or with `--status back --handback`, which then stores it even on a piece not out, the status untouched: `— report: DONE_WITH_CONCERNS`); an empty value clears a link); a piece not done that
waits on an event to come, not on the user, is `--status deferred
--until CONDITION`, the event kept on its line (`— until: three
closures`) and in the viewer's remains until another status clears
it; `ask PATH --title TITLE --problem WHAT --risk "N/10 — what is lost"
"question" [--choices "A = … | B = …"] [--recommend "A, why"] [--items "x | y"]
[--by P<n>] [--see F2] (--mockup NAME | --pending P<n> | --no-picture
WHY) [--replaces O<n>]` puts a question under Open (it refuses one
without a problem or a risk rated out of ten, without a picture decision
or breaking the picker grammar, or with an option that states no
cost: `A = effect; cost` for every option, the `--items` question's
answers too,
`check`'s `open-picker`; `--replaces` closes O<n> in the same write, a
Decision `by me`; `--dry-run` also prints the card's picker; `ask PATH
O<n> --by P<n>|none` sets, changes or clears the `--by` link of an open
question (`--no-picture WHY` beside it, in the same call, says why it
needs none and drops a picture a piece still owed it), `check`'s
`question-loop` fails a question asked by a piece that awaits the user's
word, which the write refuses to create, and `prepares-waits` one asked
by a piece (or whose pending picture is drawn by one) held on that very
question, a hold naming `O<n>`: both refused at the write, `ask --by`
and `piece --hold` pointing to `piece PATH P<n> --builds O<n>` and `ask
PATH O<n> --by none`, the piece building the question instead of
preparing it); `ask PATH O<n> --recommend "LABEL, why" --reason TEXT`
changes an open question's recommendation, the label validated as at
filing (one of its choices, `check`'s `open-picker`) and the reason
required: one event keeps the recommendation it replaced and why on
the question, `show` printing `— recommendation changed from LABEL:
REASON` on its line (JSON: `recommend_change: {from, reason}`) and
the viewer's card a muted *changed* line under the case; it takes no
other flag (`--by` goes in its own call), refuses an answered or
closed question, and files no decision, the recommendation being
advice and not the user's word; `answer
PATH O<n> --decision TEXT [--date D] [--replaces X<n>] [--take N<n>…]` files the answer as a Decision
`by user`, prefixed `O<n>:`, closes the question and takes the viewer
entries, in one write; `word PATH P<n> --word W [--date D] [--take N<n>…]` files
the user's word on a piece as a Decision `by user` and changes the piece
in the same write (`drop` sets it dropped; another word must be one the
piece awaits and leaves its `awaits` once every awaited word is given);
`word PATH --series 'P7 P4 P5 P3' --word commit[,push] [--quote TEXT]
[--take N<n>…]` files one word naming a series of pieces that will await
it later (`commit P7 P4 P5 P3, push`): it is heard like any word (the
user wrote since the earliest named piece was asked, or `--take` files
the viewer's entries), refused for a piece that is dropped, obsolete or
already holds a commit, or not in the ledger, and stored as one
`series_words` row per piece (migration 034), `--quote` the user's
message (the series as filed by default). Each row is consumed by the
`piece P<n> --awaits commit` write that follows, only when the gate
has a green verdict for the staged tree that write captured (`bin/gate-run.sh`,
below, Tests): the
same write files a Decision `by user` quoting it, `P<n>: "commit"
(series, QUOTE)`, with the `led_to` edge `word` writes, and the piece no
longer awaits commit; with no verdict or a stale one nothing is consumed,
the piece awaits as before and the line says the series word waits for a
green gate. A piece outside the series is untouched. `show` prints each
series still waiting, `series word: commit P4 P5 P3, push — waiting for
P4` (JSON: `series` on the ledger and on each piece it names; the
viewer's card, a `Series word:` line); `close` drops what is pending
and says `dropped: …`. `series-filed` and `series-consumed` are
outcomes of the `words` mechanism of `threads-report`;
`allow PATH commit,push,merge [--until DATE] [--take N<n>…]` files the
user's standing grant (migration 038, the `grants` table, one row per
ledger): while it holds, the word-gate hook passes a commit, a push or a
merge it covers without a word on a piece, under the conditions of its
own (the word-gate hook, below), and `allow PATH --revoke` takes it away.
A new grant replaces the old; `--until DATE` (YYYY-MM-DD, not past) ends
it at the end of that day; the actions are `commit`, `push` and `merge`,
anything else (a rebase, a reset, a branch deletion, a tag) is refused:
no grant covers it. Both are filed only from the user's words, heard as
`word` hears them: a message of theirs in this session's transcript
newer than the last grant change, a viewer entry (`--take N<n>`, a text
entry; for a revoke also the viewer's Revoke entry, a `revoke` action),
or a word another session carried (`--carried-by SESSION_ID --message
ID`, the message naming the ledger and each action, or `revoke`). The
status line says it, `auto: commit, push, merge until DATE`, and `show
--json` carries `grant` (`{actions, until}`, null for none). `allow PATH
--used ACTION --refs SHA,… [--pieces P<n>,…]` is the filing of one use,
by the hooks; it grants nothing and needs a grant that holds;
`fact PATH "TEXT — where found"`, `constraint PATH QUOTE --where W`,
`decide PATH TEXT --by user|me [--note N] [--date D]` and `noticed PATH
TEXT` add one line to Facts, Constraints, Decisions and Out of scope,
noticed (`constraint` strips one pair of outer double quotes from
QUOTE). `fact` and `noticed` take `--until P<n>:commit` or
`--until P<n>:verified`: the line is done, and out of the live view, in the
write that records a commit on that piece (`piece --commits`) or sets it
verified; `edit PATH F<n>|Z<n> --until EVENT` sets or changes it (an empty
EVENT clears it), and any other form, an unknown piece or an event the
piece has already reached is refused. `retire PATH F<n>|Z<n> --why WORDS`
takes a fact or noticed line out of the live view by the user's word, an
event `undo` and `restore` take back; the line stays in the history and
a decision citing it keeps its reference. A command that gives a new id
prints it alone on its first line.
The user's words are traced to the user's own messages in the running
session's transcript (found from `$CLAUDE_CODE_SESSION_ID` under
`~/.claude/projects/`): `word`, `answer` and `decide --by user` without
`--take` are refused unless the user wrote after the item asked (a
session cannot give itself the word it waits for; a peer session's or
a delegate's message does not count; what counts is a message the user
typed, one typed while a turn ran (the `queued_command` attachment of
origin human, not its `queue-operation` records, nor one of another
origin), and the answers and notes of a dialog; every other tool result
is refused). The file is the one named by the session id: a session
continued after `/clear` writes a new file whose `derived-from` record
lists the earlier ids, and whether `$CLAUDE_CODE_SESSION_ID` can lag
behind it is not measured (the id of a plain session matches its file),
so the file is not followed on to a descendant. The quote of `new --goal`,
`goal --quote` or `constraint`, when not found in a message of the user's is
warned of, exit 0, unless `--said-in WHERE` says where it was said
(stored, shown on the line). No transcript found: a warning, nothing
checked. `docs/journal.md`, section 4, has the rules.
A word the user typed to another session, which relayed it, is filed
with `word PATH P<n> --word W --carried-by SESSION_ID --message ID` (and
the same with `--series`), which reads it from the carrier's own
transcript instead of this one's. It holds only when the user said, in
this session or in the viewer, `@NAME carry my word` (taken back by
`@NAME stop carrying my word`) before the word; NAME's peer messages
come, by the journal's `sessions` table, from SESSION_ID; ID is the
`uuid` of one prompt the user typed in that transcript (never a tool
result, hook text, subagent or summary record, nor a peer message); it
names Ledger (or the repository), each piece and each word, as in
`Ledger: commit P7`; it is newer than the pieces' await and not used
before for them. Any failure is refused, naming the condition, and
recorded as a `words.carried-refused` outcome; a filed one is a
`words.carried` outcome per piece, with the carrier's session id, the
message id, its time and the transcript's path also in the decision.
`criterion PATH D<n> (--met EVIDENCE | --unmet WHY | --unmark | --text
T | --goal G<n>)` marks a criterion `[x]` with evidence or `[-]` with why, takes the
mark back to `[ ]` (`--unmark`, its evidence or why cleared), or
rewords it, and
`criterion PATH new --text T` adds one; a criterion is tied to a goal of its ledger (migration 036): a new one to the latest goal not done, or the goal `--goal G<n>` names, and `criterion PATH D<n> --goal G<n>` ties an existing one to another; `show` and the JSON export say `goal`, and `check` warns (`criterion-goal-done`, never a failure) of a criterion not met whose goal is done; `edit PATH ID --text T` rewords
a fact (its pointer with `--pointer`), constraint, decision, question detail or noticed line (`Z<n>`),
or the latest Goal's title, In short and Context (`edit PATH goal
--text T --short S --context C`, any of them; the quote stays the
user's); a piece's detail is
`piece --what`'s. `choice PATH O<n> --add "LABEL = effect; cost"` or
`--drop LABEL` changes the options of an open question under the grammar
`ask` keeps (refused, nothing written, for an added option with no cost
after `; `, a label too long or holding
`;` or `?`, a duplicate label or effect, a question left failing
`open-picker`). `renumber PATH OLD NEW` gives an item an unused id of
the same kind; every structured reference follows by key, free prose is
never rewritten, and it refuses while the inbox holds an entry about OLD
not taken. `close` ends by listing the closed ledger's `Out of scope,
noticed` lines under `noticed, to carry: N`, and `new --carry CLOSED`
(an address or `L<id>`; refused when no closed ledger answers to it)
starts the new ledger with them. A second live ledger in a place (the
same directory or its `.claude/`) is a fork: `new` refuses it, naming
the live ones, until `--confirmed "the user's words"` is given, and the
new ledger then holds those words as a Decision by user; `--confirmed`
with no live ledger beside is refused.

`piece PATH P<n> --diff` captures the diff a piece awaiting its commit
word would commit: `piece --awaits commit` does it on its own, and
`--diff` refreshes it after the index changed. The tool runs `git diff
--cached --no-color --no-ext-diff` and `git write-tree` in the ledger's
project (the directory of its address) and stores the text, the tree and
the id of the project's repository in `piece_diffs`, one row per
piece, a later capture replacing it. The diff is cut after the last whole
line within 512 KiB, and the write says so (`diff: stored +12 -3, tree
a1b2c3d (cut at 512 KiB of 700 KiB)`). `--diff PATH` reads the index
of PATH instead, a `git worktree` of the same repository (any other path
is refused), so a piece built in a delegate's worktree shows its change
without copying it into the main checkout. An empty index keeps a diff
already held (`diff: nothing is staged; the one held stays`) and is
refused when the piece holds none, so no commit card asks the word with
nothing to review.
A project that is no git working tree refuses `--diff`, and is only said
beside `--awaits`. A hook never captures: hooks write no ledger.

`inbox PATH` prints the viewer's entries no session has taken, or `inbox:
nothing pending`, and writes nothing; `--wait` blocks until one is pending
and exits 1 when `--timeout S` runs out, `--follow` prints each entry once
until stopped (TERM, INT or HUP end it with 0), holding a burst back until
`--quiet S` seconds (60 by default) pass without a new entry. An entry
a session took while it was held is not printed whole: one line,
`N<n> (TIME, KIND) taken meanwhile by ACTOR`, says who took it, so no
session files it twice, and writes a `threads` outcome
`replies.taken-meanwhile` (with `--quiet 0` entries print at once, as
before). `take PATH
N<n>…` marks entries filed, in one `take` event, and prints `taken: N1;
pending: none`; it refuses an unknown entry, one taken before, and a call
with no entry. `waker PATH on|off` switches the ledger for `bin/ledger-waker`
(one `waker` event, off by default) and refuses any other word. `mockup PATH
FILE|DIR… --question O<n> [--name NAME] [--replace]` reads the files into
the journal as pictures of an open question (refused for a question not
asked under Open, or a `--name` that names none of the pictures placed or
several sources); `mockup PATH FILE --question O<n> --choice LABEL` places
one file as that option's picture; `mockup PATH FILE --piece P<n>
--before|--after` places one file as a side of the piece's before and
after (refused for a directory, several files, both sides or neither).
`--replace` takes away what the question, the option or that side held;
`--question` and `--piece` are exclusive, `--choice` goes with `--question`
only, and nothing is written on a disk.

An id is never reused: the counters live beside the events, so an
answered, dropped or undone item does not give its id back. Each writer
runs as one `BEGIN IMMEDIATE` transaction that records an event with
every row's before and after, and writes only when `check` on the result
fails nothing it passed before and names no failure on the item written;
it prints the line and the status line, `Status (TITLE) — criteria …`,
TITLE the latest Goal block's title (the ledger's address when none is
set), so that two live ledgers in one session are told apart. A second
writer waits for the lock and gives up with exit 2 after 10 seconds.
`--dry-run` on every writer but `new`, `take`, `close`, `mockup`, `waker`,
`purge` and `prune-pictures` prints a unified diff of the `show` text and the status line the
change would give and writes nothing (exit 2 with the refusal when it
would refuse).

`piece PATH P<n> --status out` claims the piece for the session
(`CLAUDE_CODE_SESSION_ID`, or `--session ID`; refused without one);
another session's `--status out` on it is refused, naming the holder
and the time, and any other status clears the claim. `--status
verified` needs `--verified-by WHO` (`me`, the route that checked it, or
`peer: SESSION`). A piece out or back that goes back to `--status
planned` says why with `--cause brief|split|depth|contract|env` (the
brief lacked something, the piece was cut wrong, the tier or effort was
too low, the delegate broke the escalation contract, the environment
failed), refused without one and on any other change; `show PATH P<n>`
lists the returns, one a line. A session that takes over a piece another
left out runs `piece PATH P<n> --claim`: the claim moves to it, the
status stays out, and no return is recorded. Each dispatch of a piece
is announced with its ANNOUNCE block (the delegation skill's hook does
it): `piece PATH P<n> --announce FILE` (`-` reads stdin) stores the
block parsed (model, effort, highest axis and its level, the risk with
its `N/10` when the RISK line gives one, the mode and whether attended)
as a row of its own, a retry or an identical fan-out block included,
and prints `assessment recorded on PATH P<n>`; a block without the
ANNOUNCE line or one of WHAT, WHY, WHICH, RISK, MODE is refused, exit
2, the reason a sentence on the last line. The piece's line gains
`— dispatched: 2× (last: sonnet, medium, stakes low, risk 2/10)`,
`show PATH P<n>` lists each one with its time, and `undo` takes one
back like any write. When the delegate hands back, the same hook runs
`piece PATH P<n> --status back --handback`: a piece out goes back and
the one line `hand-back recorded on PATH P<n>` is printed; a piece in
any other status stays as it is, `P<n> is verified; the hand-back
changes nothing`, exit 0, so the ledger shows back, never further,
until the orchestrator verifies it; `--handback` with another status
or another flag is refused, exit 2. A piece built from the answer to a
question names it: `piece PATH P<n> --builds O<m>[,O<k>...]` (open
questions, one piece a question, the list replacing what the piece
built, `--builds none` clears it); its start is refused
while any of them is open (`answer O<m> first`), and the viewer draws it on
the question's card, under the picker, its plan, risk and pictures
there and one button, `Answer and start P<n>`, which sends the answer
and, once it is accepted, the start (a start that fails then leaves the
card saying `Answered; the start of P<n> was not sent: REASON` with a
`Start P<n>` button that sends the start alone); the piece has no card
of its own while a question it builds is open; one building several is
drawn on each open one's card, the button `Answer and start P<n>` only on
the last of them still open. The piece it replaces goes `piece PATH
P<k> --status obsolete --obsoleted-by P<n>` (refused on a piece out,
or when P<n> is obsolete or dropped): terminal like dropped, its line
ending its head with `— obsoleted by P<n>`, out of the live counts and
of `check --final`, in the viewer's record with its successor's chip in its head
and on its ties line. `show --json` gives each piece `builds` (a list of `{question, decision,
text}`, the last two null while open) and `obsoleted_by`. `undo PATH` puts back the last event that changed the
ledger's items, in an event of its own, one level, refused once a row
changed since; the inbox's takes are never undone. `restore PATH --to
E<n>` puts back every item-changing event after `E<n>`; without `--to`
it lists the last ten events and refuses. `purge L<n> --confirmed`
removes a closed ledger made by mistake, its events and every row of its
items, from the journal: `L<n>` is the id `close` prints (and the dry run
shows), the only word that names a ledger that way for a write. The journal is
first copied with SQLite's online backup to
`journal.db.before-purge-L<n>-YYYYMMDD-HHMMSS` beside it (refused if that name
exists), then the rows go in one transaction, with the picture contents no
other ledger's picture shares; it prints the counts and the
backup path. Without `--confirmed` it prints the ledger's place, name, closed
time and the row counts per table and exits 2, writing nothing; a live ledger
or an unknown id is refused. It is irreversible: the purge is no event of any
ledger, so `undo` and `restore` cannot bring the ledger back; the backup is
the way back. `prune-pictures [L<n>] [--older DAYS] [--confirmed]` removes the
pictures no piece, question or choice names any more (the rows a `--replace`
or an `undo` left behind) that were placed more than DAYS ago (7 by default),
and every stored content no picture points to. Without `--confirmed` it lists
each one (ledger, last owner, name, size, placed date) and the totals, exit 0,
writing nothing. With it the journal is first copied to
`journal.db.before-prune-YYYYMMDD-HHMMSS` (refused if that name exists), then
one transaction deletes them; it prints the counts, the bytes freed and the
backup path, and says `ledger vacuum` shrinks the file. It is no event: an
`undo` or `restore` that names a pruned picture still works, the name has no
picture. `vacuum [--dry-run]` compacts the journal file: the write lock is first taken for an
instant with a 5 s busy timeout (refused with `another session is writing the
journal; try again` when it is not free, before anything is copied), the journal is
then copied with the online backup to `journal.db.before-vacuum-YYYYMMDD-HHMMSS`
beside it (refused if that name exists), `VACUUM` runs and the `-wal` is
checkpointed (`wal_checkpoint(TRUNCATE)`) so the file itself shrinks. It prints
the bytes on disk (journal plus `-wal`) and the logical size (`page_count` times
`page_size`) before and after, and the backup path. `--dry-run` prints
`page_count`, `freelist_count`, `page_size`, the logical size and the bytes on
disk, and writes nothing. Like `purge` it is no event, and the backup is the way
back. `githook install|uninstall PATH` (below, The gate) takes a git
repository's path, not a ledger's. The `self-routed` check fails
a piece in flight, awaiting no word, routed `peer:` to the ledger's own
project (the session that holds the ledger): keep it or route it to a
delegate.

## The hooks

Fifteen words of `ledger hook NAME`, each reading the payload on stdin,
writing no ledger and turning any error of its own into exit 0
(`commit-record` files commits through `piece --commits`; `session-start`
and `stamp` write the waker's session tables). A word that is none of
them exits 1, which no event reads as a refusal, and a PreToolUse refusal
is also recorded as a `refusal` row of `outcomes` under the hook's name.
The orchestration skill registers all but two in its front matter and
`session-start` in its `hooks.json`; `stamp` and `session-start` are
also what the waker needs, registered by the user (The waker, below).

- **heartbeat** (PostToolUse, Bash): when the command it ran names
  `ledger … check` or `ledger … status`, the last `Status (TITLE) —`
  line it finds in the output goes to the user as a `systemMessage`,
  its title naming the ledger. `check` also counts repeats: a line
  that has not changed since the last check is marked `unchanged ×N`.
  The count is kept on the ledger's row, not as an event, so an undo
  does not move it; `check --peek` reads without counting. A piece
  `out` with no event on it for 60 minutes (`LEDGER_STALL_MINUTES`
  changes the budget) is named `stalled:`. A piece ready to send
  (planned, awaiting no word, its `after:` pieces verified, kept or
  dropped) that has stayed planned for more than 2 hours
  (`LEDGER_READY_LIMIT`, in minutes, changes the limit) is named with
  its age, `ready, unsent: P65 (2 days)`; the resume view lists it
  under `Ready, unsent:`, the viewer's card says `ready, not sent for
  2 days`, and `stats` counts the unsent pieces per route.
  `piece P<n> --hold WHY` holds a planned piece back on purpose: the
  status line says `held: P22 (waits for P28)` instead, its line `—
  held: WHY` and its card `Held: WHY`; `--hold ''`, any other status,
  or every piece WHY names (`P<n>`) being verified, kept, dropped or obsolete
  clears it.
  `piece P<n>` refuses a changed `--scope`, `--problem` or `--plan` once
  the user's word on the piece is pending (an inbox entry carrying a word,
  not yet taken) or given (a `word` since its latest `--awaits` write): the
  word was given for what the piece said, and a wider change is a new piece.
  The same value, a first fill and every other flag stay allowed; a new
  `--awaits` lifts it, in that same write and after it until the next word.
- **brief-constraints** (PreToolUse, Agent): reads the Constraints of
  the session's ledgers, and a brief that names a path one of them names
  (`vendor/`, `units/time.py`) without carrying it verbatim is refused.
- **brief-piece** (PreToolUse, Agent|Task): with a live ledger in the session's
  place, a dispatch whose prompt has no header line `Piece: <absolute .md
  path> P<n>` between its BRIEF line and the first blank line after it is
  refused, as is one naming a piece that is neither ready nor out and
  claimed by the dispatching session (a
  relative or non-`.md` path is refused naming what was found). `Piece:
  none — WHY` lets a delegate that is no piece through. A dispatch that
  writes (unless its `Tools:` header is Read, Grep, Glob alone or its
  `Permissions:` say read-only) and has no `isolation: worktree` is
  refused, naming the piece, while another piece is out with a writing
  dispatch this hook let through (kept in `dispatches/SESSION_ID` beside
  the journal); readers always pass. No live ledger: it passes silently.
- **delegate-seen** (PreToolUse and PostToolUse, any tool): what a
  delegate does is seen, not written by the delegate. A call carrying
  `agent_id` is a delegate's; on an agent's first call its own
  transcript (the payload's `agent_transcript_path`, else
  `<session transcript without .jsonl>/subagents/agent-ID.jsonl`) is read
  for its first 64 KiB, and the `Piece: <address> P<n>` header of the
  brief in its first message binds the agent to that piece, the commands
  of its `Gates:` header (in backticks, else its clauses split at `;` and
  `then`, less a trailing `green`, `passed` or `clean`) kept with the
  binding. An agent whose brief has no such header records nothing. Every
  call of a bound agent is recorded against its piece; a Bash call whose
  command contains a named gate command is a gate running until its
  PostToolUse. All of it goes to `delegates/SESSION_ID` beside the
  journal, never to the ledger's history, and a session's file untouched
  for seven days is removed when another is written; the viewer reads it
  (see Viewer). It answers nothing and never opens the journal; the
  standard library alone, no bundle. Registered by the user's settings on
  both events for every tool, which is its cost: a hook on every delegate
  tool call.
- **journal-write** (PreToolUse, Bash): refuses a command that writes
  the journal file, or its `-wal` or `-shm` companion, by hand: `sqlite3`
  on it without `-readonly`, `>`, `>>`, `tee`, `cp`, `mv`, `rm`,
  `install`, `sed`, `perl` or `ruby` in place, or interpreter code that
  opens it. A hand write skips the write path: the check that the ledger
  is no worse after it, and the events `undo` and `restore` read. A
  command whose program is the launcher passes, a `sqlite3 -readonly`
  read passes, and the refusal names the `bin/ledger` commands to use.
  It reads the words of the command, quotes respected, so a quoted
  message that mentions a write passes.
- **finish** (Stop): when a ledger has a piece, no piece is planned,
  out, back or blocked, and nothing waits on the user (Open empty, no
  word owed), a stop whose ledger fails `check --final` is sent back
  once with the FAIL lines and the finish steps. A turn that ends to
  wait is never refused: a ledger whose only failure is its deferred
  pieces waits on their event as it would on the user, and its stop
  goes through. So does one that fails besides only on criteria
  unmarked, each served (`for:`) by deferred pieces among its
  unfinished ones or by no piece at all: they wait on the same event.
  A criterion met without evidence or not met without why, or any
  other rule failing, still sends the stop back; `check --final` itself
  still fails. The retry is let through
  whatever it did.
- **inbox** (Stop): pending viewer entries refuse the stop once,
  verbatim, with the filing steps.
- **status-stop** (Stop): when the session's ledger has a piece out or
  back and its status line differs from the last one this hook showed for
  the session (kept in `status/SESSION_ID` beside the journal file), the
  line is printed as the hook's `systemMessage`, the text `check --peek`
  gives. It blocks only for a started piece (planned, awaiting no word,
  not held) that is ready: exit 2 naming it, until it goes out or is
  held with `piece --hold`; otherwise exit 0, nothing when unchanged or
  without a ledger. The retry (`stop_hook_active`) goes through.
- **ask-capture** (Stop): the user's last typed message, read from the
  session's transcript, is cut into candidate asks: a sentence ending in
  `?`, and a sentence of three words or more that opens (after an optional
  "please") with an imperative verb of a short English and French list
  (`lib/ledger/hooks/ask_candidates.rb` holds the rules; fenced code and `>`
  quoted lines are skipped; a sentence that is only a poll such as
  `remains?` is no candidate, and a message holding one records a
  `polls.typed` row once). A candidate is settled when an ask filed after
  the message quotes it or a span of it (`user-ask --quote`), or when the
  session marked it with `user-ask PATH --not-an-ask QUOTE`. While one is
  unsettled the stop is sent back (exit 2) listing each, with the two
  commands, and recorded as an `asks.unfiled-held` row; the retry
  (`stop_hook_active`), a session with no live ledger, no readable
  transcript or no candidate goes through. It gates and never writes a
  ledger.
- **titled-codes** (Stop): the session's last reply is read from its
  transcript (the text blocks of the main thread after the user's last
  message; no tool calls) and a code of an item of the session's live
  ledgers (`G P O U Z`, and `D X F`, titled by the head of their text)
  that stands without its title is sent back once (exit 2), each listed
  with its title. The title must be in the code's sentence (a sentence
  ends at `. `, `! `, `? ` or a line break) or in brackets right after
  it: the whole title, its first three words, or any four consecutive
  words of it, case and spacing folded. A code in backticks or a fenced
  block, a number that names no item and an inbox entry (`N`, which has
  no title) are not read; with two ledgers the code is read in each and
  one title is enough. Each code refused is a `replies.code-untitled`
  outcome; `ledger code-false-positive PATH CODE [WHY]` records a wrong
  refusal as `replies.code-false-positive` (it writes no ledger item).
  The retry goes through.
- **one-list** (PreToolUse, TaskCreate|TodoWrite): while the session has
  a live ledger, a task list is refused, the reason pointing to
  `bin/ledger piece PATH new ...`. A call whose payload carries `agent_id`
  (made inside a subagent) passes; with no live ledger it passes.
- **viewer-guard** (PreToolUse, Bash): refuses a command that starts or
  stops the viewer or the waker (`ledger-viewer`, `ledger-waker`,
  `rake server:start`, `rake server:stop`), also through `bundle exec`,
  nice, timeout, low-priority, env, nohup, `sh -c`, `eval` and a path to
  the bin: the user starts and stops them; a session restarts the viewer
  in place (`rake server:restart`, which passes). A command that only
  names a program (grep, echo) passes. Stdlib only.
- **edit-record** (PostToolUse, Edit|Write|NotebookEdit): appends the
  absolute path the tool edited to `edits/SESSION_ID` beside the journal
  file (`LEDGER_JOURNAL` moves it), one path per line, no duplicates; an
  edit of a path already there touches the file, whose time is the
  session's last edit (what `stale since` reads). It answers nothing; the standard library alone, no bundle.
- **commit-record** (PostToolUse, Bash): after a command naming git, a
  HEAD that moved since the session last saw it in that repository
  (the first sight only remembers; kept in `heads/SESSION_ID` beside the
  journal) gives the commits `old..new`. They are attached with `piece
  --commits` to the one piece whose commit word this session filed and
  that holds no commit, else to the one piece awaiting commit; when no
  one piece is meant, one line names them so the session files them. A
  commit some piece of the ledgers already holds (the session filed it
  itself in the command that committed) is left out, and the hook is
  silent when all of them are held.
  Never blocks; silent when nothing moved. `check --final` warns of a
  piece given its commit word that holds no commit.
- **word-gate** (PreToolUse, Bash): in the main session (no `agent_id`),
  a `git commit`, `git merge` or `git push` in a project with a live
  ledger is refused without the user's word on file, also through nice,
  timeout, low-priority, env and `sh -c`. A commit needs a piece given
  its commit word that holds no commit yet; a merge that lands something
  (`HEAD..BRANCH` not empty) needs one given its commit word or its
  merge word (`word PATH P<n> --word merge`) that holds no commit yet,
  and the merge commit, filed on the piece by commit-record, spends it;
  a push needs a piece given its
  push word after the last push to the same remote the hook let through
  for the repository (kept in `pushes` beside the journal), so one word
  pushes each remote once, and a command's pushes are recorded together
  only when the whole command is allowed; the remote is the one the command names,
  else the branch's push remote, else `origin`. The push word of a series
  (`word --series … --word commit,push`) gives a push too, once every
  piece the series names (the dropped and obsolete left out) holds a
  commit; the push spends it, which the hook, writing no ledger, records
  as a `words.series-consumed` outcome (detail `series EVENT: push`)
  that `show` and `close` read. A push spends every series ready when it
  goes. A commit word consumed from a series is an ordinary commit word
  to the hook. A call the words above refuse is not the last word when
  the ledger holds a standing grant (`allow`, above) that holds and
  covers it: the grant's conditions then decide. Commit: some piece is
  verified, awaits commit and holds no commit yet, and the staged tree
  has a green gate verdict (`bin/gate-run.sh`); only the staged tree, so no
  `-a`, `-i`, `--amend` or path. Push: it names the branch's tracked
  remote and branch (`branch.B.remote` and `.merge`) or none, is not
  forced (`-f`, `--force*`, a `+refspec`), takes no option but `-u`,
  `-q`, `-v`, `-n` and the like, and every commit it publishes
  (`REMOTE/BRANCH..HEAD`, as the last fetch left it) is recorded on a
  verified piece of the ledger. Merge: one branch, `--ff-only`,
  `--no-ff`, `--no-edit`, `-m` and `-q` the only options, and either
  every commit of `HEAD..BRANCH` is recorded on a verified piece, or the
  branch's tip tree has a green gate verdict (a fast-forward lands that
  very tree; the tree a merge commit would land is not known before, so
  no verdict is asked of it); `--no-commit` is no option it covers, so a
  merge under a grant lands a commit. A merge the words let through
  (another piece holds an unspent word) is released the same way: the
  pieces of its commits that still await merge are named in a use.
  A grant that was revoked or whose last day is
  past covers nothing: the refusal is the one above, unchanged, and so
  is every ledger's with no grant; with a live grant that does not
  cover the call, the refusal adds why. The gate only decides: it writes
  no ledger. Each use is filed as a Decision `by me`, noted `standing
  grant`, `standing grant: ACTION P<n>… SHA…`, with a `led_to` edge to
  each piece, and the piece no longer awaits the word (`allow --used`),
  by the commit-record hook, after the command and through `bin/ledger`:
  a commit once it has landed; a push or a merge, which the gate leaves
  in `grant_uses/SESSION_ID` beside the journal, once the same command
  went through (the push's remote-tracking ref reached the HEAD the gate
  saw, the merged tip is in HEAD). A push git refused, a merge that did
  not land or another command files nothing, and a use that cannot be
  filed is told on stderr (exit 1, non-blocking). No live ledger, a delegate and
  any other command pass silently.
- **skill-gate** (PreToolUse, Bash): in the main session (no `agent_id`)
  with a live ledger in its place, a `bin/ledger` command that writes is
  refused until the session has invoked the orchestration skill with the
  Skill tool (or its slash command), also through nice, timeout,
  low-priority, env, `sh -c` and `sh bin/ledger`. The transcript is
  scanned for the call, stopping at the first hit, and a hit is kept in
  `skill_calls/SESSION_ID` beside the journal. The accepted skills are
  the `ACCEPTED` list of the hook: orchestration and threads. `show`, `check --peek`,
  `status`, `stats`, `survey`, `match`, `brief`, `help` and `inbox` pass, as do a
  delegate, a place with no live ledger, an unreadable transcript and
  any other command.
- **uncommitted** (Stop): the recorded files a git repository still
  shows as changed (`git status --porcelain -- PATH`), in a repository
  whose project has a live ledger where no piece awaits commit, none
  is out and none carries `--no-commit WHY` (deliberate scratch work), are sent back once as `files you edited are uncommitted and no
  piece awaits commit: PATHS; file one with --awaits commit ...`. Once
  per distinct set of files (its digest is kept in `edits/SESSION_ID.sent`),
  and the retry (`stop_hook_active`) goes through. Without a record or a
  live ledger it passes.
- **session-start** (SessionStart): the entries waiting at the start,
  and on a start, resume or compaction the resume view of the session's
  ledgers. First it records the session for the waker: its id, its
  messaging socket's path (`CLAUDE_CODE_MESSAGING_SOCKET`; the token
  beside it is never read), its directory and its ledgers. Whenever a live
  ledger is in the place, whatever the source (a cleared session has
  lost the skill too), the context opens with `Ask the user to type
  /orchestration before anything else, unless they already did in this
  session: ledger writes are refused until they do.`
- **stamp** (Stop): the turn's end in `session_stops`, the waker's test
  of idle. It starts without the bundle and writes through the
  `sqlite3` program (`/usr/local/bin/sqlite3`, `LEDGER_SQLITE`
  overrides).

Every Stop hook lets its retry (`stop_hook_active`) through: `finish`,
`inbox`, `status-stop`, `titled-codes` and `uncommitted` send a stop
back at most once per state, `ask-capture` holds only until its retry,
and `stamp` never refuses.

The session's ledgers are the live ones whose address is directly in
the session's directory, its `.claude/` or its scratch directory.

## The viewer

The status line reaches the user only when a session runs a check.
`bin/ledger-viewer` (or `rake server:start`; `rake help` lists the rest)
serves every live ledger of the journal, a Sinatra app on Puma listening
where `config/app.rb`'s `bind` says (`tcp://127.0.0.1:4590` by default).
Callers sign in (sesam: a password, from an invitation that
`rake user:invite NAME=…` prints once), except those on a network the
`lan` setting names, none by default. The index is the projects as a tree of ledgers (`render/index*.rb`,
`public/index.js`, `public/index.css`). A project family is a row of
its own where ledgers in one place have no relation between them
(drawn "no relation drawn", siblings); a ledger is a row, a ledger
under another by `ledger under` sits under it, in the live goal it
names (its row says "subproject of NAME · G3"), else after the goals.
A ledger's row says its name and where its file is, the title of its
first live goal that has no parent ("+k live goals" for the others,
"no live goal" for none, never a done goal) and what it owes in six
states, a zero left out: `◆ N waiting` (what the user owes: a question
to answer, a word to give, an answer to read, a fired trigger to pick
up, with the oldest age), `● open`, `‖ parked`, `▲ fired` (also counted
as waiting) and `⚑ flagged`, then the next step the ledger holds (else
the first piece a reader would take, said to be derived). One rule
rolls a row up: its own figures, then "+N waiting in k subprojects"
for the ledgers under it, so a parent folded over a waiting subproject
never says that nothing waits; a family row adds its ledgers by the
same rule. A row opens to its live goals as child rows (title, pieces
verified, kept, criteria met, what waits under it, by the parents the
ledger holds), the item the session wrote last (the pin, `◉`), the
ledgers related to it and the live pieces and questions no goal holds
("N not placed"). A questions held until a commit is not owed and is
never counted as waiting; it is listed apart, with what the user sent
and no session has taken, under *The sessions' turn*. A ledger not
written for seven days while something waits is marked *dormant*.
*Resume* has one row for each project, the last item the session wrote
in it or under it; the band says where the user was (the newest pin
of all), what moved and what waits. *Moved since you looked* reads
each ledger's events since the user's last mark (`POST /l/ID/seen`, a
*Mark seen* button, or *Mark all seen*), split into what asks something
of the user and what else moved (`Ledger::MovedSince`; a state change,
an answer and a fired trigger are events), and says nothing of a
ledger never marked. *Waiting on you* is the queue across every
ledger, grouped by ledger, the ledger that moved last first, three
entries each and "+k more", with each group's oldest age. Every entry
is a link to `/l/LID#VIEW/ITEM` (the answers view for an ask, the outline
for the rest); a plain click opens the ledger page's own pane (the
fragment of `/l/ID/pane/ITEM`, its forms, its answer and words, mark
read, parent and what is inside it) in the queue's place on a wide
page, in a sheet on a narrow one, the open item in the URL
(`#open/LID/ITEM`), with the queue's previous and next, and Close puts
the focus back on the entry it was opened from. A ledger named
`LEDGER-SFX.md` shows as `project · SFX` wherever its name does.
A ledger page has the questions as
a list beside it when the page is wide enough for both (waiting on you,
sent, being prepared, then the other sections), above it otherwise;
what waits on the user (questions to answer and words owed) is in one
order on the page, the index queue's, the oldest wait first: the head's
next step names the first, Waiting on you and the side list list them
in that order, and a receipt's next card follows it (the page script adds
an *Order* choice, *Oldest wait* or *Highest risk*, and a *Show* choice,
*All*, *Risk 4+* or *Risk 7+*, above Waiting on you);
each option of a question is a tile with what it does and costs, and
each card after Send offers the next question. The note box sits under
the Goal, folded; "Leave a note" opens it. The Goal section shows every
block not done, newest first, each headed by its `G<n>` chip, with its
title, its short line and its context, the user's own words folded under
them (open when the block has neither title nor short); the done blocks
are folded under *Done goals · N*, newest first, each with its
evidence. On top of the page, the ledger's name with the newest
active goal's short line under it, the next step as the head's one
filled button ("Answer O1: …"), "Leave a note", then the settings that
are not the work folded under *Details*, whose summary says their state
(`Details: waker off, batch off`): the path and the session's status
line, without its title (the page names the ledger), the waker's
switch, the batch switch and *Abandon the ledger*. Then what remains
(questions to answer, answers sent and not read by the
session yet, questions being
prepared, criteria not met straight under the Goal, unfinished pieces
with a fold to propose their order, failing shape checks) with what is
done folded below. A planned or deferred piece with nothing to say yet
(no problem, risk or plan, no word awaited, no picture, no issue such
as returned, stalled or ready and not sent, nothing sent on it) is one
row under Unfinished pieces (title, status, id, the links
icon) that opens into its card; a link to `#piece-P<n>` opens it. Out,
back and blocked pieces, and any with something to say, stay cards; a
blocked piece says what blocks it straight under its title; a piece whose
word is sent while it still awaits one shrinks to a line leading to its
card in Sent. A piece
out or back shows its gates as chips (`unit failed`, coloured by
state, the time on hover), the detail of the last one failed under
them, and its helper's report folded (*Report: DONE_WITH_CONCERNS*);
once verified it shows neither, and `show PATH P<n>` keeps both.
A piece being worked on carries a running icon beside its status tag: a
turning one for the session's own step (`piece --doing`), a gate running
(`piece --gate NAME: running`, or a gate command named in the brief that
a delegate's call is running, as delegate-seen saw it) or a delegate
seen acting (its last call within 20 minutes); a still, muted clock once
a piece out has had no delegate call for 20 minutes ("Quiet for N min").
The step shows on the card of a piece out or back and on that of a
verified piece awaiting its word (and its row in the record). Its words
are the icon's title and accessible name; with `prefers-reduced-motion`
the running icon stands still. A piece with no step, no gate and no
delegate seen shows none.
A delegate's calls move the page's stamp, so the icon is drawn as they
come.
Every piece card (in flight, waiting on a word, on record) and every
question card carries a RAID line under its case, each part left out
when it has nothing to say: the risk (its ten-step meter; on a piece
the work risk, `work N/10`, the rated RISK of its last dispatch once
it was dispatched, else its own `--risk`, a kept piece's among them,
the number Waiting on you sorts and filters by; or *no risk
rated* for a piece in flight, unless it is planned or deferred and
awaits no word), its issues
(`blocked`, `stalled 2 h`, `returned 2: depth, unrecorded`) and what it
depends on (`serves D2`, `answered by P5`, `see F2`), and on what decided it
(`decided in X2, X5`, each linked to its row in the record).
Under the head of every piece card and open row, one ties line says what
it is tied to in id chips, each part left out when empty: `waits for`
(a settled piece muted with a tick, an unsettled one with its status on
hover; the line opens with `ready —` on a planned piece whose waits are
all settled), `needed by`, `obsoletes`, `obsoleted by` and `builds` (the
question it builds); each chip links to where the page draws the item,
and an obsolete row carries its successor's chip beside its status.
What opens every piece card (in flight, waiting on a word, on record)
under its head, before the ties and the fold: its *Context:* paragraph
when it has one (`piece --context`), then a *Serves* line spelling out,
one line each, the criteria it serves (`--for`: the id chip and the
criterion's text, without its evidence or check) and, when a question's
answer led to it (the question it builds, or a decision with a led_to
edge to it), `chosen in O3: the question's title`; then the fold, titled
*Technical scope* (the detail, `--what`). A card with none of these
keeps its look, the fold's title apart.
The record opens with a fold titled *Risks, decisions by me, open questions,
issues, dependencies (n)*, five lists: Risks (every rated
one, highest first), Decisions by me (the session's reviewable
judgements, each with what it rests on), Open questions
(each one asked and not answered), Issues (blocked and stalled pieces, failing
checks, noticed lines) and Dependencies (each after or by piece not
settled, each deferred condition). A stalled piece says so in the side
list too (`out · stalled 2 h · with sonnet`).
A question already answered counts as the session's turn, not the
user's. Every request reads the journal. When its ledger changes (any
ledger, for the index), which the server pushes over `/events` and the
page also polls for (every 3 s while the stream is not open, every 30 s
while it is), the page shown fetches again what it draws from and draws
anew, in place, only the parts the server now draws differently: a
ledger's page fetches its model (`GET /l/ID/model`, below) and draws its
views, band and pane from it; on the index its rows, its band, its queue
and its summary; on the links page its head and both lists. (The ledger
page's *written* slot is the server's, drawn with the page: it is as the
page opened until it is loaded again. The rail is drawn by `public/rail.js`
from the index's model, below, on the ledger page and on the index, and
follows any ledger.) There is no *Ledger changed* note and no *Refresh* button,
and the index never reloads itself. The page does not move and the focus
stays, and a fold keeps its open state. A part you hold (a form in it,
the note and the order form included, differing from
what the server sent, its picture open, a send on it in flight or not
yet confirmed, or an item of the tray from it; focus alone does not hold
it, it follows the part drawn anew) is left as it is and says *Changed
since you started*, naming up to three of the sections that differ, with
an *Update* button, which draws it anew and puts back what was
typed or chosen where its field still is, the note's text included.
What was picked or typed in an answer form and not sent is also kept in
`sessionStorage` per ledger and item, saved as the page is left, so it
survives a reload or a restored tab, and put back when the page loads
again, a line on the card saying so (a choice no longer offered is said,
nothing sent; a form whose send is in flight, landed or unconfirmed is
not saved); a reload restores no scroll position of its own. A page
that cannot be fetched, a ledger closed or no longer served and an ended
session are said in the page head, the page staying as it was:
*Live updates paused* (*reconnecting* when the live stream has been down
for 10 seconds, else the page could not be read), *This ledger is closed
or no longer served* with a link to *All ledgers*, or *Signed out* with
a *Sign in* link. The status goes by itself once the page follows the
ledger again. The user starts it; no hook does.

**When it is not running.** Only the user starts the viewer, so a reply
must not leave its detail only on a page nobody can open. `ledger
viewer-status PATH` asks the health URL (`GET /health`, which answers `ok`;
`LEDGER_VIEWER_URL`, Settings and environment, or the first `bind`
address) with a timeout of 1 s and prints `viewer up` (exit 0), or
`viewer down (REASON)` (exit 1; the reasons: `connection refused`, `no
answer within 1 s`, `answered 503, not 200 ok`, or the system's words). It
asks anew at each run; a probe that finds the viewer down is the outcome
`replies.viewer-down` of the ledger. The status line, shown by `status`,
`check`, `survey` and the Stop hook, ends with `viewer down` while the
probe says so; it reads the last probe, kept in `viewer/probe` beside the
journal and shared by the sessions, for 30 seconds, and only then asks
again, so a run of status lines makes one request. The mark says that
the detail must ride in the reply: `ledger viewer-status PATH
--detail-inline` says so (it asks anew, records `replies.detail-inline`,
and is refused while the viewer is up). The mark is a guess the user can
contradict: when they say the viewer is up, `ledger viewer-status PATH
--up --quote "the viewer is up"` files their words (the quote is looked for
in their messages as a goal's is: a warning when it is in none, unless
`--said-in WHERE` says where) and the viewer counts as up for that session
alone, in the line and for `--detail-inline`; the word is `viewer/up/ID`,
and another session, or the same one after seven days of silence, does not
have it. It writes no ledger item, and, as it writes outcome rows and that
file, the skill gate treats it as a writer.

**Closed ledgers.** The index head links to *Closed ledgers*, `/closed`:
a table of every closed ledger, the last closed first, each row its
`L<n>` and title (the last goal's, else the project's name), project,
the day it closed (`2026-11-23`), *finished* or *abandoned* (told by the
close's `--abandon`) and the criteria met, a link to its page. A closed
ledger's page, `/closed/L<n>`, is the ledger page drawn read-only, under
a banner *Closed DATE, finished* or *Closed DATE, abandoned*: its head,
Goal, criteria not met, and the record of pieces and decisions, with the
folds, the links (to `/closed/L<n>/why/…`, which is read-only too) and
*Open in a new tab* as on a live page, and none of what writes: no form,
no send, word, answer, comment, drop, close or abandon, no waker switch,
batch switch or tray, no *Leave a note*, no inbox, no Waiting on you
(`Mute` stands for the form builders, so no part can draw one). Its body
carries `data-page="closed"`, which the page script gives no parts and
never polls `/stamp` or `/events` for, nor fetches again to renew keys:
the page stays as drawn. A closed ledger has no URL id of its own (it
shares its address with the next live ledger there), hence the row id;
the pictures of a closed ledger are served under the same signed keys as a
live one's, `/m/k/TOKEN/L<n>/NAME`. Nothing is posted to a closed ledger:
there is no route for it.

**The ledger page.** `/l/ID` of a live ledger is one page: the ledger as
a tree of threads in six views (`public/threads.js`,
`public/threads_layout.js`, `public/threads_pane.js`, `public/threads.css`,
`public/threads_pane.css`, linked by the page): *Outline*, *Map*,
*Focus*, *Board*, *Answers* and *Record*, with the band above them and the
pane of the selected item beside them (under them, as a sheet, on a phone).
**The shell.** The index and the ledger page share one shell
(`public/shell.css`, `public/shell.js`): a band of one line (at most
3rem), a row of tabs (2.5rem) and, under them, columns that each scroll on
their own from 64rem, the page itself not scrolling. Nothing caps the
page's width: extra width buys columns, never text or gutters (the type is
the same at every width, the edges at most 1rem). From 64rem: the rail
(3rem collapsed, one square for each ledger with what it owes; 16rem open:
the ledgers as a tree, what waits, Resume), the view and the pane (22 to
34rem, set by a splitter: a focusable `role=separator`, Left and Right
move it by 1rem, Home and End to its bounds, the width kept for each width
class in the browser). From 100rem the page shows two views side by side
(the Outline with the Map, one selection; the Board alone takes both);
from 140rem a context column (28rem) takes the pane's folds, open. Under
64rem there is one view, the pane a sheet (Min 3rem, Half 45dvh, Full) and
the rail a drawer. The band says where the ledger page's user is in three
places (what the session wrote last, what is selected, where the user last
left the ledger), each a link that moves the selection by the fragment, so
the browser's Back returns; entries sent from the page and not filed are
marked on the item they name and counted in the band, which warns when the
ledger's waker is off, so no session follows the inbox. A settled row is
one line (1.75rem), a live row two (3.5rem), a Board card 5rem; settled
siblings fold into one line. The legend is behind the `?` button.
`test/browser/layout.cjs` measures all of it at 390, 1280, 1920 and 2560 px.

`/l/ID/threads`, the address of the page before the two were one, answers
301 to `/l/ID`, the fragment (the view and the item) kept by the browser.
The sections below that describe the old ledger page's cards, sent forms
and sections describe the closed ledgers' pages, which keep that layout
read-only; a live ledger's words, answers, comments and tree actions are
the pane's (described last in this section).
The tree is derived from the same document the ledger page reads and
never stored (`Render::ThreadsTree`): goals are the roots; an item hangs
under its parent, the edge the ledger holds (`--parent`), at its real
depth; one with none hangs under a goal, as before: a piece and a
question under the goal their criteria serve, else under the first goal
(a criterion's goal is stored since migration 036, `criteria.goal_id`, but the page still draws from the first), a noticed line under the first goal. Each thread's state is
derived from its own status and shown as a word, a colour and, for
parked, a dashed edge: a piece is *dropped* (dropped, obsolete),
*parked* (deferred), *waiting* (awaiting a word, or blocked), *done*
(verified), *unopened* (planned) or *live* (out, back); a kept piece is
*waiting* when it awaits a word, *done* with evidence, else *live* and
flagged (`kept-no-evidence`), its why-line "kept: REASON" either way
(kept is a reason, not a state); an
open question is *waiting*, an answered one *done*; a goal is *live*
until marked done; a noticed line is *unopened*; an ask (`U<n>`) hangs
under the item it sits under, else under the first goal, *live* while it
is asked and not answered (the session's turn), *waiting* once answered
and not read (the only ask state that waits on you), *done* once read or
acted on, *dropped* when another replaced it. Its next step is the one the ledger holds
(`--next`), else a piece's doing line, else its plan, and its return
point the one it holds (`--return`); a parked piece's trigger is a badge in
words, armed or fired. Keys 1 to 6 (and the tabs) switch
view, one selection is shared by all and kept in the URL's fragment
(`#focus/P3`, so it survives a reload), a title or a code selects its thread in the view you are in (the
pane follows and takes the focus on its heading; the *Open in* buttons of the
pane's folds change view), and *h* goes back to the pin, *you are here*: the item the
session (not the viewer) wrote last, from the journal's events, drawn
apart from the selection. *An item's code* is one thing on every page
(`Render::ItemCode` in the server's pages, `window.ItemCode` in
`public/item_code.js` in the browser's, the only producers of its markup;
`test/item_codes_test.rb` keeps the old classes out): the letter on a pale
half, the number on the chip's own, in the item's state colour (each kept
4.5:1 in both schemes). An interactive code is a real link,
`<a class="code" href="#VIEW/ID" data-code="ID">`, another ledger's
`/l/LID#VIEW/ID`, named "ID, title"; a click or Enter selects the item in
place and opens its pane (on the index, the mounted one), the focus on the
pane's heading; on a phone it has a 24 px target. Every code, link or inert,
carries the same data attributes (`data-code`, `-state`, `-title`, `-reason`,
`-next`, `-touched` as an ISO time, and for a piece `-risk` and `-plan`, the
first line of its plan cut at 80 characters), written by both producers from
`Render::CodeFacts` (the server's pages) or the page's nodes (the script's),
and `public/item_code.js` draws from them alone the one tip, a popover placed
by CSS anchor positioning: code and title, state and reason, next step (or
"no next step recorded"), last touched as an age, a piece's risk (N/10) and
plan. It opens on hover over any code, and on focus of a clickable code or of
the link or button that holds an inert one; mouse out, focus out and Escape
close it. A record's code
(X, F, C, N, D) reveals its record instead: the Record tab, or the pane
when the record is there, scrolled to, opened and focused
(`#record/X3`). Where a code sits inside a link of its own (a row, the
band's places, the index's queue) it is an inert span and the row is the one
target and tab stop; where a title link stands beside a code it is out of the
tab order, doing what the code does. The codes in the words of a pane and of
the Record's decisions are links when the item is known; a closed ledger's
page, which has no pane, draws them inert; the legend's samples and the
Map's root chip (a scroll control) are not codes. The Map keeps the same
semantics in an SVG `<a>`. Each pane has a named *Why* link to the
links page of a piece. *Map* (key 2) draws the tree left to right in an
SVG, a box per thread sized to its text (its code, its state in words and
colour, its title wrapped to two lines): a column per depth, a leaf on
the next row, a parent midway between its first and last child (the
geometry is `public/threads_layout.js`, run alone by
`test/threads_layout_test.rb`); a parked thread is dashed, a dropped one
struck, a done one dimmed by colour, the selection has a heavy border and
the path to it heavier edges, the pin is drawn on its box; the Map also
draws what waits on what as dashed arrows to the item that waits (behind
the boxes) and lays the goals side by side. A minus or plus
button beside a thread with children folds its subtree on the map (the
outline's rule for what is folded to begin with, the path to the
selection always open); Tab follows the drawing, top to bottom then left
to right, each box a code, a title and its fold button; a code selects its
thread, its tip anchored to a box laid over it, and the map scrolls inside
its own box, never the page. A thread with a
parent stands under it at its real depth, in the outline's nesting and
the map's columns. As a stopgap for the items that have none, the map
folds a goal's children that no edge placed under group nodes by kind
(pieces, questions, noticed, and asks that sit under no item), each
with its count and its own minus or plus, closed unless the selection is
inside it; an item with a parent is never in a group, and the outline
and the board do not group. A thread marked done with
live or waiting threads inside it keeps its state word and says
`· N live inside` (the tree's `open_inside`) on its map box, board card,
outline row and Focus card. Focus also says `come back to:` the return
point of the selected thread. *Board* (key 4)
draws a column per state (unopened, live, waiting, parked, done,
dropped), each card its code, title and next step, a title selecting it;
a column shows four cards and a *+k more* button for the rest (*show
fewer* folds it again; a selection beyond the four opens its column).
Focus's *Open in* buttons name Outline, Map, Focus and Board, and Answers
for a thread with asks; Focus lists a thread's asks apart from what is
inside it. *Answers* (key 5) lists every ask with its state, settled
ones first (those whose thread is done and those another ask replaced),
then the rest, oldest first within each (the server's order,
`Render::ThreadsAsks`), and reads the one chosen in full: what you
asked, the thread, the answer, then *You also asked:* with the other
unread answers by title. Opening an answer never marks it read: a
button *Mark read* does, per unread answer, by posting a `read` entry on
the ask to `/l/ID/say` (no text; a form of the viewer like any send, so
the same token and origin checks); the session files it with
`user-ask PATH U<n> --read --take N<n>`, and the button reads *Marked
read: the session files it* until then. Unread answers are counted as a
badge on the Answers tab, on each thread holding some (outline, board
cards, Focus cards) and as a disc on its box in the map. The views are drawn by the script from a JSON The views are drawn by the script from a JSON
document in the page (`script[data-threads-data]`), the model, which the
page's live update fetches again as `GET /l/ID/model` (the very JSON the page
embeds, one builder for both), the views drawn again from it with focus
kept on the same code. The header's slot (`[data-stamp-slot]`) says when the ledger
was last written, and `stale since` when it stands stale, as the ledger
page's head does (`Render::Written`). The page writes no ledger item: it posts the note of a
view opened to `/l/ID/threads/seen`, which files an outcome row
`page.view-opened` (detail: the view), and `return-points.shown` (ref: the
thread; detail: its kind) when the pane shows a return point; the viewer files `page.mark-made`
(ref: the ask; detail `read`) once a "Mark read" send is committed, and `page.ledger-seen` when the user marks a ledger seen (a POST to `/l/ID/seen` with the page's token, the viewer's actor in the row's `session`; `Ledger::LedgerSeen` reads the last one back, the export's `seen_at`), through
`Ledger::ThreadsEvents`, the same
origin and token checks as a send, and `threads-report` counts them.

**Attachments marker.** A row that has something to look at carries a
small marker: one glyph and a count for each kind, *picture* (an image
or a screenshot), *page* (an HTML mockup), *figure* (a text figure) and
*diff* (the piece's staged diff), under one accessible name, "2
pictures, a diff". The counts are the export's `attachments` on every
piece and question (`ledger show --json`; an option's own picture is
drawn in the option and not counted), the page's nodes carry them as
`attach`, and one helper draws the marker, in Ruby
(`Render::Attachments`) for the rows the server draws and in
`public/threads.js` for the rows the script draws, from the same glyphs
(`test/attachments_test.rb` keeps the two alike). It is on the Outline's
rows, the Map's boxes (hung on their bottom edge), Focus, the Board's
cards, the heading of each group of the Answers view, the Record's rows
of done pieces and of its RAID lists, the band's waiting entries and the
index's queue and Resume rows (which name their ledger, `data-att-lid`).
A click on it selects the item and opens the pane on its Pictures fold,
or on the change for the diff glyph; on the index it opens the item of
that ledger. The legend names the four glyphs beside the states, and
`test/browser/attachments.cjs` checks all of it at 390, 1280 and 1920
px, with the contrast of its text and strokes at 4.5:1 in both schemes.

**Band, pane, Record.** The *band* is fixed at the top: where the session
is (`◉`, its goal first), what is selected (`▸`), while a standing grant
holds `auto: commit, push, merge until DATE` (the word `auto` alone on a
phone, the phrase in its title) with a *Revoke* button that sends a
`revoke` entry, refused when there is no grant or one is already asked,
shown as *Revoke sent* until a session files it with `allow PATH --revoke
--take N<n>`, `⚑ N triggers fired` and
`▲ N not filed` when there are any, and *Waiting on you N · M in flight*,
which opens a panel: what waits on you (each with its owes line; a fired
trigger with *Pick up*), the entries sent and not filed, the pieces in
flight with their doing line, the shape checks failing and the counts that
were the old page's tiles (pieces verified, kept, criteria met, answers
unread). The *pane* is GET `/l/ID/pane/ITEM`, a fragment the script fetches
on each selection and again when the page's data moves (`rev`) by a change
that touched its item (or that is not known to have touched others),
keeping
what was typed (by field id), the radio picked, the folds opened, the
scroll and the focus. For every kind (goal, piece, question, ask, noticed
line) the case or the answer comes first (a piece awaiting a word: *Your
approval*, a button per word with its step risk, *Push*, *Merge* and
*Deploy* asking to confirm; a question: its choices and the answer form; an
ask: the answer, your words and *Mark read*; a piece with a fired trigger:
*Pick up*), then the words (context, plan, problem, risk, done when,
evidence, the staged diff and the gates), *Where it stands* (parent, inside
it, next step, return point, return path, trigger, route, commits), the
folds (asks under it, criteria, decisions about it, pictures, the inbox
entries sent about it, each *sent, not filed* or *filed by SESSION*), a
comment and the *Tree actions*. At 390 px the pane is a sheet at the foot
(Min, Half, Full). Every form posts to `/l/ID/say`, one inbox entry, and a
session files it; the page says *sent, not filed* from the inbox itself, so
a reload finds it so, a sent action's form is replaced by that line (no
second send, and `Say` refuses one in any case), and a refusal (409) is said
in the form with what was typed kept. The tree actions are those of
`Ledger::InboxAction` with exactly its fields: `re-parent` (`parent`; a
piece, a question or a noticed line), `park` (`trigger`, composed by the
script from its kind and argument, and the plan as text; a piece),
`merge` (`into`, the same kind; a piece or a question), `not-a-thread`
(text, why; a piece or a noticed line), `open-here` (text, the title; a
goal, a piece or a question), `done-and-back` (a piece), `supersede`
(`by`, another ask; an ask), and on a noticed line `open` (text, the
user's note, optional) and `keep` (text, why, required), on an answered or
read ask `acted-on`; one the item does not take is disabled and says why.
A noticed line's pane leads with its four buttons (Open, Keep, Not a
thread, Re-parent), each opening its form in *Tree actions*; a kept line
says *kept by you: WHY*. Beside each entry sent and not filed, in the
form's place and in the *Inbox entries* fold, a *Withdraw N<n>* posts to
`/l/ID/withdraw`: the entry is removed unless a session took it first
(otherwise the 409 says *already taken by SESSION*), and the pane draws its
form again with what the entry said put back in it. Each form names the commands a session files it with
(`Ledger::InboxActionShow`), `PATH` in each. *Pick up* is a note to the
session (no `ref`; its text begins `Pick up ID:`), on the row, the card,
the band's panel and the pane. The *Record* tab is GET `/l/ID/record`:
the ledger's own controls (the waker's switch, a note to the session, close,
abandon, the proposed order of the planned pieces), then the old page's
record (criteria marked, pieces done, dropped or kept, constraints,
facts, decisions, what was left out of scope), its lists in the states'
words: a piece row says its state (*done*, *dropped*, or *live* for a
kept piece without evidence) and its why-line, and a noticed line its
`Z<n>` code and *unopened*. One legend, folded under the tabs' header
and so above every view, names the six states, what kept is and the
marks; every surface (the pane, the rows, the Board's columns, the Map's
boxes, the Answers, the Record) says those words and no others. An ask
waiting on an unread answer has its *Mark read* on its row, its Focus
card, its Board card and in the band's waiting entries as in the pane
and the Answers; a noticed line's pane leads with *Not a thread* and
*Re-parent* (the actions the tool takes on it) and, disabled with
their reason, *Open* and *Keep* (P37).

What the cards page held and the pane did not (a page of its own under
the ledger's address; its route, and the redirect and the hint that led to
it, are gone) now lives in the page itself. The *Pictures* fold of a piece or
a question that has no picture holds the request for one (the kind, what
it should show: a `picture` entry on the item; a line says it was asked
until a session files it; none once a picture is placed). A question's
answer form has a box under each option, and under each item of a
question answered per item (which has its own radios, `pick:ITEM`), sent
as the answer's notes (`note:KEY`); an option whose text says `in your
comment` is not sent without it, and *Send comment only* sends the boxes
and the overall words as a comment on the question, no answer. A word
and a comment on a piece or a question have a second button, *Stage*
(`public/threads_staged.js`): the item waits in the tray, kept per ledger
in the browser, its form replaced by a line with *Remove*; the band says
*N staged* and its panel lists them with *Send all (N)* behind a
confirm, one request (`POST /l/ID/say-batch`, as before: each item is
checked by the rules of its own send, all are filed or none, the items
refused marked with why). *Waiting on you* in the band's panel takes the
order (the oldest wait first, or the highest risk first) and the risk
filter (all, 4+, 7+) of the old page (`public/threads_waits.js`, from
`band.waits`: each question to answer and word to send with its rating and
its place in the oldest-first order; what has none, an answer to read or a
trigger to pick up, is unrated and last), the choice kept in the browser.
What a piece builds (`piece --builds`) is a *Builds* fold of the Record tab
and a line of the piece's evidence in its pane (`Builds O1 open`); the
question's answer form has a second button, *Answer and start P2*, while it
is the last open question the piece builds: the answer, then the piece's
`start` word, two entries. Pieces that await the same words (two or more,
`other` apart) have a block at the head of the band's *Waiting on you* panel
(`public/threads_groups.js`, from `band.groups`): what sending does (pieces,
words, the highest step and work risk, what cannot be taken back) and *Send
all N words* behind a confirm, one `POST /l/ID/say-all`, one word entry per
piece, refused with nothing sent when a piece no longer awaits exactly those
words. The delegate the hooks saw on a piece out is a line of *Where it
stands* beside the route (*at work: last call Edit*, or *Quiet for N min*).

A ledger page reads, top to bottom and in the tab order: crumbs, the
title, the goal's short line, the next step (the id, then `Your word:
TITLE`, the words as icons and in text), *Details* folded, the tiles
(Waiting on you, Unfinished pieces only when some are, then Criteria,
which links the met-criteria fold once all are met, and Work verified;
they share each row), Waiting on you, the side
list folded as *Sections of this ledger*,
then the Goal with the user's words folded and the criteria not met
under it. With room (a page wider than 60 rem) the side
list stands beside, Waiting still above the Goal; in a window 64 rem
wide or more both folds are open, and the page script keeps each fold's
own state for a narrow one. A
*Skip to waiting work* link comes first and shows on focus. A
criterion's serving pieces are counted (`16 pieces: 15 verified, 1
kept`), their links folded; the section of what was sent is *Sent,
not read by the session yet*, the filed ones *Filed (N)*.

A piece and a question open with a short title in words (at most 60
characters, before the first `: `) and the detail after it: the card's
head shows the title, the detail under it; the side list, the index
queue and the "Answer O1: …" link show the title alone. `check` fails
a longer title on a piece in flight or an open question (`titles`);
settled pieces keep their lines. The detail fails the same check when
ids outnumber words two to one (`details`); codes are named with
`— see:`. A code whose letter is not one of the ledger's kinds (`W1`
from another note) fails `codes` wherever it stands alone in item text,
unless an open question's `— see:` names an item that holds it; the
user's words in double quotes and `` `code` `` are not read.

Ledger text is rendered as the small part of Markdown it uses, on the
server, from text escaped first: `**bold**`, `*italic*`, `` `code` ``,
`_italic_`, `[text](https://…)`, `[text](#anchor)` and bare http and
https links everywhere; paragraphs, `-` and `1.` lists, `>` quotes and
fenced code in the Goal's words, the inbox entries and the answers shown
on a card. No HTML written in a ledger reaches the page, and no script
library has to be trusted to sanitise it. `$…$` is left as written.

What the page takes, all as inbox entries, of the kinds
`Ledger::Hooks::Entry::KINDS` names (read from an entry's `ref`: none,
`O<n>`, `P<n>`, `U<n>`, `order`, `close`, `abandon`; a tree action by its
`action`, with no `ref`), the one list `inbox` and the hooks use:

- **An answer** to each open question, which carries its case:
  `— problem:`, `— risk: N/10 — …` (rated 0 to 10, shown on the card's
  RAID line as a meter coloured by band), each option `X = what it does, what it
  costs`, and `— recommend: X, why`, shown under the question's title:
  the problem and the plan as labelled facets, the options as the form's
  own choices, the recommended one marked *recommended* with its reason
  (with `— items:`, an *Options* row and a *Recommended* row instead).
  `check` fails a
  question without its problem and risk, or, once it can be answered,
  without described options and a recommendation (`open-described`).
  A piece carries the same `— problem:` and `— risk:`, and a
  `— plan:` (what the session will do), shown under its head; one
  awaiting the user's word must give the first two (`piece` refuses
  it otherwise), and the journal refuses a rating outside 0 to 10.
  A question that offers its
  answers (`choices: a | b`) gets one button per option, a comment box
  per option and an overall one; the entry carries `choice` and
  `notes`, and the server refuses an option the question does not
  offer. With `— items: x | y` it gets one row of options per item and
  a comment per item; the entry carries `picks` ({item: option}) and
  `notes` by item. The server refuses an answer with no pick (a per-item
  one with no item picked) and one whose picked option says `in your
  comment` with that comment empty. With a pick made and a comment
  written (overall or on an option), *Send comment only* sends the
  comments, the option comments with them, as a comment on the question
  (below), leaving the pick in the form; with no pick and a comment
  written, *Send answer* reads *Send comments* and does the same, and
  with nothing written it is disabled. The ledger items a question names with `— see:
  F2, C3` are spelled out under it, in a fold; ids are never guessed
  from its text, where a review's own "C3" would read as Constraint C3.
- **Nothing**, for a question still being prepared: one whose `by:`
  piece, or the piece drawing its `mockup: pending (P<n>)`, is not
  verified (or kept). It is listed under *Being prepared* with the
  piece and its status, no form, and the server refuses an answer to
  it; the status line names it `being prepared: O9 (P36)`, and its wait
  starts only once it can be answered. When that piece is deferred the
  card says *Waits for P36, deferred until CONDITION* instead of that
  the piece is still preparing. A question whose `by` piece awaits the
  user's word (a loop `check` reports as `question-loop`) is not
  waiting for it: it is drawn answerable, with its picker, and its meta
  line says *P36 waits for your start; this question can be answered
  now*.
- **A comment on a question**, not an answer (to ask for more before
  answering): below an open question's answer form, a fold *Ask about
  O<n>* with its own *Send question*; the entry carries `comment: true`
  and the text, plus the comments written on its options or items as
  `notes` (never a `choice`), and the server refuses it empty or once the
  question is no longer open. It replaces nothing, and an answer sent after it need
  not name it; the card stays a question to answer, with *asked: N<n>,
  sent HH:MM · not read by the session yet* until the session takes it, and only
  that line and the fold are redrawn when it is sent with `fetch`.
  `ledger inbox` shows it as *comment on question O<n>, not an answer*.
- **A picture asked** of a card that has none: a question with no
  mockup placed and none pending, or a piece (under Waiting on you or
  Unfinished pieces) with neither its before nor its after placed,
  offers a fold *Request a picture*: the kind (*any*, the session picks
  the cheapest that settles it, first and selected; *text*, a text
  figure; *svg*; *screenshot*; *page*, a working web page) and *What
  should it show?*, sent by its own *Request picture*. The entry is on
  the card's id and carries `picture` (the kind) and the text; the
  server refuses it empty (400), of a kind not in that list (400), or
  once the id is no longer a card on the page (409). It answers nothing
  and gives no word: it replaces nothing, and an answer or a word sent
  after it is taken as before. Until the session takes it the card
  says *picture asked: N<n>, sent HH:MM · not read by the session yet* and offers
  no second fold; on a card under Waiting on you only that part is
  redrawn when it is sent with `fetch`. The session files it by drawing the picture and
  placing it with `mockup --question O<n>` or `mockup --piece P<n>
  --before|--after`, then taking the entry. `ledger inbox`, the Stop
  hook and *Your messages* show it as *picture asked for O3 (svg)*.
- **A comment on a planned piece**, before it goes out, and with two or
  more planned, **a proposed order**, refused unless it names each
  planned piece once and puts none before a piece it waits for (both
  400). With script the order is a list of the pieces'
  titles, each with up and down buttons (44 px targets) that rewrite
  the comma field below it; the field stays, and is the whole form
  without script.
- **A word on a piece** the ledger says awaits one (`— awaits: start`,
  on a planned or kept piece; `commit, deploy`, `other (what)`; the
  words are start, commit, deploy, push, merge; an `other` word has a
  *Done* button, its *what* shown above as *Needed:*): its card under Waiting
  on you reads problem first (head, problem and plan, its RAID line,
  then *Technical scope* folded) and has
  a button per word, the one for all of them filled and first (no click
  is the wait); while the piece awaits a commit, merge, push and deploy
  have no button of their own, the combined one and *Commit* give
  them; the entry carries `word`, and the server refuses a word
  the piece does not await. A piece may carry `— scope: commit = what it
  authorises | deploy = …` (`piece --scope`, only for words it awaits,
  pruned as words are given), shown under each word's button; the
  combined button lists every word's scope under it, label first, and a
  word with none says *no scope stated*. A piece `--irreversible` shows
  an *irreversible* chip beside each button, and the legend says what
  the step, work and risk meters measure. Each
  button carries its step risk, a meter `step N/10` under it: what the
  word itself puts at stake, start 0, commit 1, merge 2, push 4,
  deploy 5, 3 more on a piece `--irreversible`, capped at 10; the
  combined button the highest of its words, `other (what)` none. The
  piece's evidence, when it has one, sits just above the buttons, with
  a link to its row in the record unless the piece is still in flight
  (planned, deferred, blocked, back, out). The
  comment folds below the words with its own *Send comment* and
  *Quote selection*, named *Comment on P<n>*. An answer or a word
  is sent with `fetch` when the page has script: the answered card is
  swapped in place for its receipt, collapsed to one row with a fold
  *Change your answer* (*Change your word* on a piece; a view
  transition), then the page scrolls smoothly to the next card waiting
  (as the Waiting view orders and filters them), which takes the focus
  and pulses once; the head's next step, the tiles, the status line, the
  side list and the Waiting count are redrawn from the same answer (a
  change by someone else in it is drawn in place too); the fold
  opens the card again where it stands; with reduced motion the same happens
  without transition, smooth scroll or pulse. While the send is out the
  pressed button reads *Sending…* (disabled, `aria-busy`) and the card's
  other submit buttons are disabled; drafts elsewhere stay editable, and
  everything returns on the answer, a refusal or *Delivery unconfirmed*.
  While the waker is off and sent entries are unread, the ledger head
  says *N sent, not read yet — no session is woken while the waker is
  off*, with a *Switch on* button (the waker's own form,
  `POST /l/ID/waker`), and redrawn with the head.
  A send that leaves nothing waiting on the user ends the receipt with
  *Nothing left waiting on you in this ledger* (`role="status"`), which
  takes the focus, *not read by the session yet* staying visible. A
  refusal (a 4xx answer) falls back to the plain form post, whose page
  shows it; a card the answer moved or removed stays on the page, which
  is drawn in place as the answer has it, the card coming into view with
  the focus where it now is; a viewer that does not answer, or
  fails (5xx), leaves the draft with *Delivery unconfirmed* and a
  *Check* button, which reads the page again and lands the send if it
  is there, else turns into *Retry*. Without script the send answers 303 to the next card waiting
  (`#p-P<n>`, `#q-O<n>`), to the answered card when none waits; a
  comment, a note or an order goes back to its own card or `#inbox`. A
  piece whose word is sent shows a receipt, *You asked: Commit + Deploy
  · sent HH:MM · not read by the session yet*, then a link to the next card waiting
  or *Nothing left waiting on you in this ledger*. Each set of two or
  more pieces awaiting the same words (none `other`) gets a bar under
  the Waiting heading. The bar says what it sends (*N pieces, M words*,
  the highest step risk and the highest work risk among them, in the
  bands of the word cards, and the ids of any irreversible piece), and
  its button (*Commit + Merge all N*) only asks: it opens, in the page,
  *Send all M words* and *Cancel* (a `details` fold, so without script
  the summary opens it and nothing is sent before the second button;
  the script puts the focus on the send button, and Escape or Cancel
  closes it and gives the focus back). The send is one request (`POST
  /l/ID/say-all`: token, Origin and Host as `/say`; refused with 409,
  sending nothing, if any no longer awaits exactly those words or has a
  word the session has not filed): one word entry per piece. The script
  sends it with `fetch`, as a card's word: the buttons are held (*Sending…*),
  the page is drawn from the answer with the pieces marked sent, and a
  refusal's message shows by the form with *Retry*, the page and its
  drafts kept; without script the form posts and the 303 brings the page
  back. Any piece in
  flight can also be dropped, as a request: a trash icon (a 44 px
  target) in its title opens a fold *Ask the session to drop P<n>
  without follow-up*, what it does, an optional reason, *Cancel* (back
  to the trash) and *Ask to drop P<n>*, the one red button, sending the
  word `drop`. Questions have the same icon, to drop (ignore) one; so a
  question never offers drop or ignore among its choices (`check` fails
  it, save per item).
- **The tray**, for sending several things at once. *Batch mode*, a
  switch the script draws in the head's *Details* fold, is off by default and
  kept per ledger in the browser (localStorage; without it the switch
  and the tray last as long as the page). While it is on, a word on a
  piece, a comment on a piece or a question (*Ask about*) and a drop of
  either go into the tray instead of being sent: the card says *Word
  commit in the tray* (*Comment*, *Drop*) with *Remove*, its form
  closed as after a send. Each button whose act goes to the tray says
  so while batch mode is on (*Commit to tray*, *Send comment to tray*,
  *Drop P2 to tray*). Answers, notes, Close, Abandon, pictures
  asked and the order are still sent at once, and an answer form says
  so above its Send. A bar sticks to the page's foot
  while the tray holds something: *N in the tray* with *Send all (N)*
  and *Empty tray* (which asks again inside the bar, *Yes, empty it* or
  *Keep them*), then each item's id, kind and text cut at one line with
  its *Remove*. *Send all* posts the
  whole tray in one request (`POST /l/ID/say-batch`: token, Origin and
  Host as `/say`, `items` the JSON list of the forms trayed); each item
  is checked by the rules of its own send, in the tray's order, an item
  seeing those before it as sent (a second word on one piece is refused
  as it would be after the first), and all are filed in one write, one
  `inbox` event, each its own `N<n>`. One item refused and nothing is
  written: the answer, JSON, names each refused item with its reason
  (400 when any is malformed, else 409), the tray keeps them all and
  marks those. Sent, the tray empties and the cards, the head's next
  step, the tiles, the status line, the side list and the Waiting count
  are drawn again.
  The tray is kept per ledger across a reload; an item whose card is no
  longer on the page says so in the bar, and *Send all* waits until it
  is removed. Batch mode off, everything is sent at once as before.
- **The close of the ledger**, only while its status line ends with
  `done: propose close`: the head reads *Ready to close.* and offers
  *Close the ledger*, a fold that says what closing does, takes an
  optional comment, and sends only with *Yes, close it* (*Cancel* folds
  it back). The entry has `ref` `close`; the server refuses it, 409,
  once the status no longer proposes the close, which it stops doing
  as soon as any entry waits, the Close sent before among them. Sent,
  the head shows *close asked* with its receipt until a session files
  it with `ledger close PATH --take N<n>`, closing the ledger and
  taking the entry in one event; a close refused takes nothing. With
  every criterion marked, no piece in flight and no question open, the
  Remains section says *Ready for `bin/ledger close`* only while the
  status line ends with `done: propose close`; otherwise it says what the status line holds the
  close on: *Not yet: an entry from you waits to be filed (N1).*, or
  *`bin/ledger check --final` still fails* when the line names nothing.
- **The abandon of the ledger**, on any live ledger, after the Close
  when the Close is offered, inside the head's *Details*: *Abandon the
  ledger* (its own icon, not the trash), a fold that says what
  abandoning does (the pieces not finished dropped, the open questions
  closed, the history kept), takes an optional comment, and sends only
  with *Yes, abandon it*, the red button. The entry has `ref` `abandon`;
  the server refuses a second, 409, while one waits to be filed, and
  one while a Close waits, when the fold is not drawn either. Sent,
  the head shows *abandon asked* with its receipt until a session files
  it with `ledger close PATH --abandon --take N<n>`.
- **A mark read** on an answer, from the threads page's Answers view,
  for an ask answered and not read: the entry has `ref` `U<n>` and
  `read: true`, no text, and the head of `ledger inbox` reads *answer
  U<n> marked read: ledger user-ask PATH U<n> --read --take N<n>*. The
  server refuses (409) an ask that is unknown, not answered or already
  read, and a second mark while one waits to be filed. The viewer never
  marks the ask itself: it stays *answered* until a session files the
  entry with `user-ask --read --take`.
- **A tree action** on a thread, sent to `/say` with the same token and
  sign-in as every send (the page will call them; none draws a button
  yet): the form's `action`, its `item` and the action's own fields. The
  entry has no `ref` (no card takes it for an answer) and holds `action`,
  `item`, the fields and `text`. `ledger inbox` heads it with what it asks
  and prints under it `file it: COMMAND`, the exact command, whose
  `--take N<n>` takes the entry in the command's own write and only when
  the entry asked for what the command does (`Ledger::InboxAction`):

  | action | item | fields | `text` | filed with |
  |---|---|---|---|---|
  | `re-parent` | `P<n>`, `O<n>`, `Z<n>` | `parent` (`G<n>`, `P<n>`, `O<n>`) | none | `piece`, `ask` or `edit PATH ITEM --parent CODE --take N<n>` |
  | `park` | `P<n>` | `trigger` (a trigger spec) | why, optional | `piece PATH P<n> --status deferred --until WHY --trigger SPEC --take N<n>` |
  | `merge` | `P<n>`, `O<n>` | `into` (`P<n>`, `O<n>`) | none | `merge PATH CODE --into CODE --take N<n>` |
  | `not-a-thread` | `P<n>`, `Z<n>` | none | why, required | `not-a-thread PATH CODE --why WHY --take N<n>` |
  | `open-here` | `G<n>`, `P<n>`, `O<n>`, the parent | none | the new thread's title, required | `piece PATH new --title T --parent CODE --route R --take N<n>`, or `noticed PATH T --parent CODE --take N<n>` |
  | `done-and-back` | `P<n>` | none | none | `piece PATH P<n> --status verified --verified-by WHO --evidence WHAT --take N<n>`, then the parent is written, which takes its return point |
  | `supersede` | `U<n>` | `by` (`U<n>`) | none | `user-ask PATH U<n> --by U<m> --take N<n>` |
  | `open` | `Z<n>` | none | the user's note, optional | a piece (`piece PATH new --title T --route R`) or a question (`ask PATH QUESTION --title T ...`), then `retire PATH Z<n> --why 'opened as CODE' --take N<n>` |
  | `keep` | `Z<n>` | none | why, required | `edit PATH Z<n> --keep WHY --take N<n>`: the line stays noticed, marked `[kept: WHY]` |
  | `acted-on` | `U<n>` | none | none | `user-ask PATH U<n> --acted --take N<n>` |
  | `revoke` | none (the ledger's own; sent by the band's Revoke) | none | none | `allow PATH --revoke --take N<n>` |

  The server refuses (409), writing nothing, an item or a target this
  ledger does not hold (another ledger's codes too), a piece verified,
  kept, dropped or obsolete, a question answered, a goal done or an ask
  superseded, a parent or a merge target that is itself done or gone, one
  that is the item or below it (a loop), a merge of a piece into a
  question, a `done-and-back` on a piece under no parent, a `not-a-thread`
  on a piece that is not planned, blocked or deferred, a trigger that is
  not one of the list, a title or a why of two lines, a field missing or
  not the action's, an action unknown. A noticed line `Z<n>` is an item
  once the tree holds it. The viewer changes no item: the take is the
  session's, and `--take` refuses an entry that is no action, one that
  asked for another thing, one taken before and an unknown one, taking
  nothing.
- **A note** per ledger.

Every box has a *Quote last selection* button (on a word card's comment
it reads *Quote selection*), hidden until text on the page has been
selected outside a form: it goes in as a `>` quote, a blank line
after it, so several quotes and comments leave as one entry; on an
answer, comment or note box the button sits under the box it fills, in
a row of its own, so Send stands alone, and on the *Ask about* and
*Request a picture* forms and a word card's comment it sits beside the
send button. A question's choice is required: the form refuses Send with
none picked (a question answered per item takes its picks, each
optional), and a choice whose text says `in your comment` opens its
comment on being picked, says what to write there and requires it; the
server refuses both as well. The radios are native; a click on the
picked one (or its label) clears it, and *Clear choice*, shown while a
pick is made, does the same for the keyboard and a screen reader (Space
on a checked radio keeps it), puts the focus on the first radio and
says *Choice cleared*; each item of a per-item question has its own.
Without script a pick cannot be taken back and the server's refusals
hold.
Every option keeps its comment fold; text written in the comment of an
option that is not the one picked says *This option is not your
choice* beside it (a line tied to the comment box, not said while
nothing is picked), and is still sent with the answer. A
card's status is one pill that opens, on a tap, to what the status
means after the word, in the same pill; an
item id is drawn in two halves (the letter pale, the number on the
chip's own colour, in gray when it has none) so the letter O differs
from the digit 0 in any
font; the trash says *Drop* beside its icon where the card is narrow.
The overall comment on a question folds until wanted, a recommended
option carries its reason under its label, and Send names what it
sends ("Send answer to O1"). A question answered and not filed yet
shows the answer sent; *Change your answer* opens holding it, and
sends as "Replace answer to O3". A question shows how long it
has
waited, from the events (a question's wait starts when it is asked, or
when the piece preparing it is settled, whichever is later; a word's
when its piece began awaiting it, keyed `P<n>:word`), a word row and a
word card too, the index the longest wait, and a question an entry
answers but no session has
filed says so. A piece's optional `— done when: …` shows under it.
Under Waiting on you, *Answered today* lists each question whose Decision
line is dated today (id, the quoted choice, a link to that line); a
Constraint (`C<n>: "quote" — where (note)`) and a Fact (`F<n>: claim —
source`) are drawn as id, words and a muted source line, a line that does
not parse as written. The Decisions fold is drawn the same way under one
small heading per date, newest first (`today` for today): a line
`DATE — [O<n>: ]what — why — by user|me (note)` is the id chip, the
words, then a muted line with the why parts, `your call` (by user) or
`the session's call` (by me) and the note; a line that does not parse
keeps the plain row, and every row keeps its `dec-N` anchor.

A question that needs a look names its picture on its Open line,
`mockup: NAME`, a picture in the journal. The page shows an
image or an HTML mockup (in a sandboxed frame) as a thumbnail tile,
15rem wide, in a strip under the question: tapping the thumbnail opens
it full size, like *Expand* below. The strip wraps on a wide card and
is one row scrolling sideways on a narrow one. A picture named
`before-NAME` pairs with the image or page of the same ledger named
`NAME` (one leading item code such as `m1-`, and the extension, are not
part of the match) as one tile of two thumbnails, *Before* and *After*;
the pair sits at the after-mockup's place. On a question answered per
item, a mockup whose name starts with the item's code (`m1-…` for item
`M1`, case-insensitive) is drawn inside that item's group instead of the
strip. Page thumbnails render the page 64rem wide (1024 px at the
default size) scaled to the tile. The answer box comes under it. A
picture belongs to one ledger, and a
ledger shows only the pictures its questions name.

The record's folds, on a live page and on a closed ledger's, draw the
pictures beside their items: a settled piece under *Pieces verified,
kept or dropped* shows its before and after as one tile (its reason for
none is not repeated there), and a decision on a question (`O<n>: "A =
…"`) shows the picture of the option it chose, a tile in a strip under
the row. Both open the pane like any thumbnail. A decision whose option
has no picture, or whose letter names none, shows none.

`bin/ledger mockup PATH FILE|DIR... --question O<n> [--name NAME]`
places them. The files are read into the journal as `pictures` rows (the
bytes as they are, with the content type the viewer serves; each distinct
content stored once, so a file placed again costs no bytes), whatever
directory or worktree the command runs in, so a peer drawing in a
worktree lands it in the ledger it names; nothing is written on disk. A
FILE is stored by its name, a DIR as one name with a row per file, its
CSS and images under it. Every FILE or DIR of one call is named on the
question, in the order given (`--name` is for a single FILE or DIR, and
is refused with several). A DIR is drawn by one of its files, the same
pick in the command and in the viewer: its `index.html` at the top, else
its single page (`.html`, `.htm`), else its single image or SVG; the
question's `mockup: NAME` keeps naming the directory, and the page's
relative CSS, scripts and images are served from the directory's other
files. A directory with several pages and no `index.html` (or none of
these) is refused by the command and, if the journal holds one, flagged
in the card instead of drawn. The first kind present decides: two pages
and an image are several pages, not the image. A directory holding only
a `.txt`, and a single FILE that is not a page, image or text (a
stylesheet placed alone), are refused. Before anything is stored it refuses a kind the
viewer would not serve (`Ledger::Pictures::TYPES`), a symlink, a name
`mockup: NAME` cannot spell, a name the ledger already placed, a missing
or unknown question, and a name that opens on nothing. On the
question, `mockup: pending (P<n>)` becomes `mockup: NAME` (the first
name placed), else ` — mockup: NAME` is added for each name. With `--replace` every picture of the question gives way to the
one new picture: a swapped picture, not a second one (the old files stay
in the journal). The change is an event, checked like any write: `undo`
puts the question's pictures back, the blobs staying. Besides a page or
an image, a mockup may be an illustration: an SVG, or a text figure
(`.txt`, ASCII art or a diagram) drawn monospace in the card, unwrapped,
at most 64 KiB; one longer than 15 lines is a tile too, its thumbnail
the first 12 lines. Each picture has *Expand*, which opens it in a pane
beside the page when the window is at least 64rem wide and in a window
over it otherwise (Esc or *Close*), and *Open in a new tab*; the page
does not reload while one is open. A mockup may load its
own CSS, scripts, images and fonts from the files it was placed with,
and nothing else. A frame in an opaque origin sends no session cookie,
so a page signed in to the viewer draws its mockups from
`/m/k/TOKEN/LID/NAME`: the files reach a frame through a short-lived
signed path, good for an hour and for that one ledger, which the page's
relative CSS, scripts and images inherit; a bad or expired key is a 404 for a
caller with no session (one signed in is served the file as `/m/` serves
it), and the plain `/m/LID/NAME` stays behind sign-in. Its pages run in an
opaque origin, by a `sandbox` CSP that holds even when one is opened
on its own, with no fetch, no form and no frame, so a mockup can
neither read the viewer's token nor post to it.

A question with several options can give each its own picture, an
after for each choice: `bin/ledger mockup PATH FILE --question O<n>
--choice LABEL` places one FILE (or DIR) as that option's picture, one
per option, `--replace` swapping it. The label is folded as `choice
--drop` folds it; one the question does not have is refused naming the
labels it has, as is an option that already has its picture without
`--replace`. An option's picture is drawn as a thumbnail inside its
tile, under its text and above its comment fold, the whole thumbnail a
button that opens it full size like any mockup; the question's own
picture, when any option has one, is labelled *Before*. A question
answered per item (`--items`) keeps its options as plain buttons, so
`--choice` is refused on it: place one picture for the question. Dropping an option (`choice --drop`) takes
its picture link away, the blob staying; `show` prints it after the
option, `— picture: NAME`. `check` warns on a plain check, never on
`--final` and never refusing a write, of an open question where some
options have a picture and others none, `pictures-options`, `O19: no
picture for options A, C`.

A piece awaiting commit, deploy, push or merge shows what the word
changes: `bin/ledger mockup PATH FILE --piece P<n> --before` (or
`--after`) places one file as that side, and its card under Waiting on
you draws the pair as one tile, *Before* on the left and *After* on the
right (on a card narrower than 36rem, a phone's, *Before* over *After*
at the card's width), each opening full size; a side already placed is refused unless
`--replace` takes it away (its blob stays). A piece with nothing to
show says why with `bin/ledger piece PATH P<n> --no-picture WHY`, drawn
on its card as a muted line `no picture: WHY`. `check`'s `pictures` rule
fails such a piece with neither both sides nor a reason, so the write
that makes it await the word is refused until one is given; `start` and
`other (…)` ask for none. `undo` takes a placed side back.

A picture shows its item as it was when placed. `check`'s
`pictures-fresh` rule names each item whose words were reworded since: a
piece with a picture whose plan, detail or problem now differs from what
it held when its latest picture was placed, an open question with a
picture whose detail, problem or choices (one added, dropped or
reworded) do. A field first set after the picture is no change, and a
rewording taken back (`undo`) is none either; status, evidence, risk,
links, awaits and route never count. The line names the item, the
fields and the picture's time, `P81: plan, problem changed after its
last picture (2026-11-22 09:45)`. It is a `warn` line on a plain
`check`, leaving the exit status as it is, and a failure on `check
--final`. While the picture is redrawn, `bin/ledger piece PATH P<n>
--picture-pending WHY` says so: a plain check announces the piece
(`P81: picture being redrawn (WHY)`) instead of warning, `--final`
still fails it until the redraw, its line in `show` ends `— picture:
being redrawn (WHY)`, its card draws the muted line `Picture being
redrawn: WHY` in place of the before/after, and the next `mockup
--piece P<n>` clears it (`--picture-pending ''` by hand). When the
picture still shows the piece after a change, `bin/ledger piece PATH
P<n> --picture-holds WHY` says so: the check then measures from that
write instead of the last picture, so a later rewording makes it stale
again, and its line ends `— picture: holds (WHY)`; one write never
carries both flags. A write that leaves a piece stale, awaiting commit,
deploy, push or merge and not being redrawn is refused; it passes with
`--picture-pending WHY` or `--picture-holds WHY` in the same write, or
once a new picture is placed.

A piece awaiting its commit word shows, under its card, the staged diff
captured for it (`piece --diff`), drawn from the journal: the viewer
never runs git. Up to 60 changed lines (added plus removed) it is drawn
inline, one coloured row per line (added in the done colour, removed in
the failure colour, monospace, never wrapped, scrolling sideways on its
own), the header lines of each file's diff (`diff --git`, `index`, `---`,
`+++`, mode, similarity and rename lines) dropped and the `@@` hunk lines
kept; past that, a summary shows the piece's commit scope text once under the
head (two lines of it, the rest behind a fold) and lists the files: those
of one top-level directory together under a head naming the directory they
share when two or more changed, a file alone in its directory at the top
level with its full path, groups and files ordered by changed lines, largest
first. Each file is a closed fold holding its diff, its row the path then
the `+` and `-` counts in right-aligned columns shared by every row; a row
carries a note only where one part of the scope names that file's exact path
(not the tail of a longer one) and no other staged path. An opened fold is
at most 60vh tall with its own scroll, both ways, inside the card, and an
"Open all" button at the head of the summary (it reads "Close all" once every
fold is open) opens or closes every file fold of that diff. A binary file says
`binary`. When two or more pieces on the page hold the same tree (the
diff's `tree`), the first card in page order draws the diff and each later
one says "Same staged tree as P<n>", P<n> linking to that card, with its own
gate line if any; the record is not changed. A cut diff says so. Its head names the checkout path and the
branch the capture read (stored with it). A piece awaiting its commit
word with no diff held draws the section anyway, saying why: nothing
was captured, or no git working tree at the ledger's place (the viewer
looks for a `.git` there; it never runs git). When the verdicts of the capture's checkout
(`gate/verdicts` in its git common directory, where `bin/gate-run.sh`
files them) name a last green tree other than the diff's, the card says
the gate last passed for another tree; with no readable verdict, or a
capture that kept no checkout, it says nothing. The record keeps
the diff after the commit: the committed piece's row under "Pieces
done, dropped or kept" draws the same stored diff, same fold and
threshold, headed "Diff of" its commit ids and without the gate
line (the verdict speaks of the staged tree only); a piece with no stored
diff or no commits draws none there.

It writes inbox entries, never a ledger's items: under each open
question an answer box, and one note box per ledger, each send filed
through `Ledger::Inbox.append` as one `inbox` event, actor
`viewer:<user>`, its entries numbered `N<n>`. The ledger's items keep one
writer, the session; the inbox has one, the viewer, and both go through
the journal's write lock, so a session and the viewer at once serialize.
In a request the viewer waits at most 2 s for the lock and then answers
503. `ledger hook inbox` refuses the session's next stop once with
the pending entries verbatim; the session files each in the ledger and
records it with `ledger take`, and the page turns it from awaiting
filing to filed. An idle session runs no hook, so an entry waits for its
next turn, unless the session watches the inbox: `ledger inbox PATH
--follow` prints each entry once as it becomes pending (already pending
ones first), `--wait [--timeout S]` blocks until one is pending and
prints them (exit 1 on timeout); both look at the ledger's newest event
id every second, read only. The `session-start` hook shows the entries
waiting at the start; the status line names pending entries (`from the
viewer: N1`), and `close` refuses while any is pending.

```text
 ┌─────────┐ POST ┌────────┐ inbox event ┌─────────────────────────┐
 │ browser ├─────▸│ viewer ├────────────▸│ journal (inbox_entries) │
 └─────────┘      └────────┘             └────────────┬────────────┘
                                                      │ Stop: hook inbox
                                                      ▼ relays them
                                         ┌─────────────────────────┐
                                         │ session files them,     │
                                         │ then ledger take        │
                                         └─────────────────────────┘
```

A POST puts words in front of a session as the user's, so it needs a
signed-in caller (or one from a `lan` network), the form token (derived
from the session and the server's secret, so a restart of the server
does not void the pages already open, and a page of another site cannot
name it), an Origin naming the viewer, and a Host `bind` permits; an
answer must name an `O<n>` still asked. A send whose token no longer
matches is refused (403), and the refusal page shows the text back in a
form carrying the current token, so nothing typed is lost. The rest
stays read-only: a ledger named by a hash of its address rather than by
a path from the URL, the text escaped, and the journal read through
`Ledger::Read` rather than `check`, so viewing never moves the stall
counter. No command files an inbox entry, and the `journal-write` hook
refuses a session's hand write, so a session cannot write one as the
user. On the network, sign-in is the authentication: name a `lan`
network only where every device on it is the user's.

The routes. Open to anyone: `GET /health` (answers `ok`), `/sign-in`,
`/invite` and `/assets/NAME`, the files of `public/` (the stylesheets,
the scripts and `favicon.svg`, the icon every page names so that no
browser asks for a `/favicon.ico` that would be a 404). A page links each
by a name carrying a digest of the bytes it is sent with
(`/assets/viewer.0123456789abcdef.css`; the prefix is in the bytes of a
file as it is in a page's), and the file is sent `public, max-age=31536000,
immutable`: a changed file is another name, so a browser fetches a file once.
A page's policy allows scripts and styles from its own origin and no
inline script (`script-src 'self'`; `style-src` keeps `'unsafe-inline'`
for the style attributes the pages and the script set); the page itself
stays `no-store`. A client that accepts gzip gets pages, files and JSON
compressed (`Compress`, outside `Mount`), and the event stream never.
Open too: sesam's JSON routes. Behind the
sign-in: `/` (the index), `/l/ID` (a ledger's page; ID is ten hex
digits), `/l/ID/why/P<n>` or `/l/ID/why/X<n>` (the links page of a piece
or a decision: what led to it, what it led to; an id the ledger does not
hold is a 404), `/l/ID/threads` (301 to `/l/ID`), `/l/ID/pane/ITEM` and `/l/ID/record` (the fragments of the page's pane and Record tab), `/l/ID/model` (the page's model, JSON) and `/model` (the index's: the node of each live ledger), `/closed` (the closed ledgers, below), `/closed/L<n>` and
`/closed/L<n>/why/P<n>` or `/closed/L<n>/why/X<n>` (a closed ledger's page
and its links page; `L<n>` is its row id, and a live ledger's or one the
journal lacks is a 404), `/m/ID/NAME[/PATH]` and
`/m/k/TOKEN/ID/NAME[/PATH]` (the pictures; ID is a live ledger's or a
closed one's `L<n>`), `/stamp` and `/events`, and the POSTs `/l/ID/say`,
`/l/ID/say-all`, `/l/ID/say-batch`, `/l/ID/withdraw`, `/l/ID/waker`, `/l/ID/threads/seen` and `/l/ID/seen`. A browser
navigating (a GET accepting HTML) without a session is sent to
`/sign-in`; a program is refused. A request outside these is a 404 page,
a 422 has its own page, a journal still locked after 2 s a 503 page, any
other failure a 500 page.

The settings are two Ruby files each ending in a Hash, read once at
boot: `config/app.rb` (`bind`, `lan`, `prefix`, `proxies`, `origin`,
`tls_dir`, `session_days`, 30 by default) and `~/.config/ledger-viewer/app.local.rb` (or the file
`$LEDGER_VIEWER_LOCAL` names), outside the checkout, read second and
winning on any key; `config/app.local.rb.example` is its model. The
local file holds `session_secret` (32 characters at least, required, so
a restart does not sign everyone out) and `tls`. A key outside
`bind`, `session_days`, `session_secret`, `tls`, `tls_dir`, `lan`,
`prefix`, `proxies` and `origin` is refused at boot, as is a `lan` or
`proxies` network that does not parse. `bind` is
`host:port` or `tcp://host:port`, one or a list, and the Host header may
carry those hosts and `localhost`. An address this host cannot bind at
start (the host on another network, an interface gone) is left out with
a line `ledger-viewer: HOST:PORT not assignable here (EADDRNOTAVAIL), not
served`, and the others are served; none left is an error. An address
that comes back is served after `rake server:restart`
(`lib/ledger_viewer/listeners.rb`). With `tls` nil the viewer serves
http; with a Hash (`ca:`, `protocol:` `own` or `acme`, `root:`, optional
`names:`) it serves https from the certificate and key kept in `tls_dir`
(`~/.config/ledger-viewer/tls` by default). `rake tls:cert` asks the
authority for the certificate (`FORCE=1` asks again), `rake tls:root`
prints the fingerprint of an own authority's root, `rake
check:certificates` says whether the certificate will be accepted, and a
new certificate is served after `rake server:restart`. Sign-in takes a
password only for now. One puma process serves with 16 threads and its
pid in a pid file under its own tmp directory.

Behind a reverse proxy, three settings work together. `prefix`
(`/ledger`) mounts the viewer under that path, for a proxy that passes
the path through: routes answer below it, a redirect and the session's
cookie carry it, and every root-relative URL a page of the viewer
writes in an attribute gets it on the way out (`lib/ledger_viewer/mount.rb`;
the script reads it from the page's `data-root`); a picture's own files
are never rewritten. `proxies` names the proxies trusted to say whom
they forward in their `Forwarded` header: a request from one is judged
by the caller it names, so a caller from outside is not taken for the
`lan`. A proxy that is NOT named is the caller itself, and one inside
`lan` would let everyone it forwards in without signing in: name it in
`proxies` before pointing it at the viewer. `origin` (`https://HOST`)
is what the browser's bar says there, the one origin besides the
viewer's own a form may be posted from, and its host one the Host check
permits: Rack takes the request's host from the `host=` of a
`Forwarded` header, which names the public name.

`rake server:start` (`DEBUG=1` for the real exception page and request
logging, `PRODUCTION=1` for `RACK_ENV=production`, the two together
refused; `SCREEN=name` or `TMUX=name` detaches it), `server:stop`,
`server:restart` (a running one re-execs in place and keeps its
sockets) and `server:status` run it. `rake user:invite NAME=alice`
makes the user when new and prints the invitation's URL, good for 7
days (https when `tls` is set), `rake user:list` lists the users with
their password, passkeys and open invitation, and `rake user:remove
NAME=alice` removes one with their passkeys and sessions.

The viewer is pushed changes over server-sent events (`GET /events`): a
page draws its changed parts anew, in place, within about two seconds of a
ledger write. One watcher thread (`lib/ledger_viewer/watcher.rb`, started
with the first stream) lists the live ledgers once a second, for every open
stream and for `/stamp`, whatever their number; a stream runs no query, and
sleeps until the watcher writes to it. A ledger that moved is one event
`ledger`, `{"ledger": LID, "version": N, "changed": ["P4", "O2"]}`: its URL
id, its version, and the item codes its journal events touched since its
previous version (`changed` empty when it cannot be told, and `version` null
once the ledger is no longer live). Each event has an `id`
(`BOOT-N`); a reconnecting client's `Last-Event-ID` is sent what came after
it, or one `reset` event, which every page takes as "read again", when the id
is of another run of the viewer or older than the last 500 events. A page
passes the stamp it was drawn with as `since`, and gets a `reset` at once
when it is no longer current. A ledger page follows its views
through the events that name its own ledger; its rail, and the index's, follow
every event. On any ledger's event (or a `reset`) a page with a rail makes
one request, `GET /model`, which holds the stamp it has as `If-None-Match`
(200 draws the rail again, 304 nothing; the scroll, the focus and the open
state of the rail stay). On its own ledger's event (or a `reset`) a ledger
page makes besides one request, `GET /l/ID/model`, which holds the stamp it
has as `If-None-Match`; the pane's fragment is fetched again only when the
event's `changed` names the pane's item (or is empty), the Record only while
its tab is shown. So a write to another ledger costs a ledger page one small
request, and one to its own at most two. `/model` carries, beside the node of each ledger, `rail`: the ledgers as the
tree the rail shows (`tree`: `{lid, subs}`, or `{family, branches}` for the
ledgers of one place with no relation among them) and the order of the
squares (`minis`), of the queue (`queue`) and of Resume (`resume`), as lids;
both pages embed it (`script[data-rail-data]`) for the first draw. The index's
queue is its own, drawn by the server. Both models (`/l/ID/model`, `/model`) carry
their stamp as `ETag` and `Cache-Control: no-cache`, and a request that
holds the stamp is answered 304 with no body. The 3 s poll of `/stamp` runs beside
it, slowed to 30 s while the stream is open and answered from the watcher's
last read; a stream down for 10 s shows
*Live updates paused — reconnecting* in the head, and the page opens it
again after 2 s, doubling to 30 s. `/stamp` and `/events` take an optional
`lid`: a ledger page passes its own and watches that ledger's stamp alone,
which its `data-stamp` carries too (a ledger closed or unknown answers a
stamp no live ledger has); the index passes none and watches every
ledger's. What a
stamp or a page reads again and again is read once while it stands: a
delegate session file (`delegates/SESSION_ID`) only when its size or time
moved (`lib/ledger/delegates_kept.rb`), and what a page derives from a
ledger's rows (`lib/ledger_viewer/memo.rb`: its document as text, its
facts, its index node, what moved in it since it was marked seen) once
per version of that ledger (its last event) and per minute, so that a
piece's stall, which time alone brings, shows within the minute. One
value is kept per ledger, the latest, and a write to a ledger leaves
every other ledger's alone. A request lists the live ledgers once
(`Ledgers#all`) and hands the list down; the index then makes a fixed
number of statements (the list and the marks), and a ledger page a fixed
number more, however many ledgers the journal holds; ages ("oldest 3 days") are worked out from the
nodes' times at each request, never kept. A sent
card reads `sent HH:MM · unfiled for N min`, a filed entry reads `filed
at HH:MM` (the take event's time), and the header reads `Last written
HH:MM` (the ledger's newest event; the ISO date before the time when it
is not today), then ` · stale since HH:MM` when any session linked to the
ledger (`session_ledgers`) has worked past that write by more than 20
minutes (the status line's rule; the viewer has no session of its own).
The page does not redraw the mark while time alone passes. Times are
local, 24-hour.

```text
 bin/ledger-viewer
 rake user:invite NAME=alice
```

## The waker

An entry the user writes in the viewer reaches a session at its next
Stop or start. A session sitting idle never gets there, so
`bin/ledger-waker`, a foreground loop the user runs as they run the
viewer, rings it: once a minute, for each ledger switched on with an
entry pending, the ledger's most recent session (the latest start or
last turn end among its sessions) is woken when its last turn ended more
than 10 minutes ago (`LEDGER_WAKER_IDLE_MINUTES`); it gets one line naming
the ledgers it is the most recent session of, and nothing else. An older
session is never woken for the ledger: if the most recent is busy, the
ledger waits.

```text
ledger: an entry from the user waits on ADDRESS; run ledger inbox ADDRESS
```

- **The switch**: off by default; `ledger waker PATH on|off`, or the
  switch under the ledger page head's *Details*. One `waker` event, which undo takes
  back.
- **Idle**: the session's last `stamp` older than the idle minutes, no
  wake since, and `claude agents --json --all` listing it `idle`
  (interactive) or `done` (background), or not at all. `busy`,
  `blocked` and `failed` never wake. A pass whose `claude agents` call
  fails is logged and ends; the next one comes a minute on.
- **The way**: a session listed idle is a live process, so the line goes
  to its messaging socket, never a resume. A session not listed, or a
  background one done (its process exits after its turn), is resumed:
  `claude --resume ID --bg LINE` in its directory, with no other flag (a
  flag starts a copy under a new id; when one does, the wake says
  `copied NEW_ID` and the session's record moves to it).
- **The budget**: at most 2 wakes an hour and 8 a day per ledger. Only a
  pending entry wakes: a stalled piece never does.
- **Every wake** is a `wakes` row, per ledger named (time, path,
  outcome), listed under the switch on the ledger's page, and printed by
  the loop.
- **The format guard**: the line format and the Claude Code version it
  was established on are in `config/doorbell.json`, with the facts
  measured then. At start the waker compares `claude --version` with the
  recorded one and refuses to run when they differ, naming both.
  `bin/ledger-waker --probe` then establishes it again on a scratch
  session (interactive, under a tmux server of its own, a throwaway
  session id, settings of its own) in `~/.cache/ledger-waker-probe`, and
  rewrites the record when the line starts a turn there. `--once` makes
  one pass, `--help` prints the usage; exit status 0 done, 1 a probe
  that failed, 2 a refusal.

What the user sets up, once. `rake waker:install` does the first two
in `~/.claude/settings.json` (`SETTINGS=PATH` for another file):
merged in, every other key and hook kept, a hook already running the
same `ledger hook` word (as the skill's `ledger-hook.sh`) left alone,
the file backed up to `settings.json.bak-waker` with its mode kept, and
the probe's directory made; run twice, it changes nothing.
`rake waker:uninstall` takes out exactly what it added.

- **The hooks**, registered in their settings: `session-start` on
  SessionStart and `stamp` on Stop, each `command -v ledger >/dev/null
  2>&1 || exit 0; exec ledger hook NAME` like the skill's.
- **`crossSessionInbound: "accept"`** in their settings: a session in
  bypass mode otherwise holds a message from outside for approval.
- **The probe's directory trusted**: `cd ~/.cache/ledger-waker-probe &&
  claude`, answering "Yes, I trust this folder" (a directory under one
  already trusted is trusted too). The probe never answers that dialog:
  it refuses, naming the step.

`rake check:waker` reports whether all of this is in place (above).

## Files it creates and reads

Written:

- **The journal**, `~/.local/state/orchestration/journal.db` (mode 0600,
  in a directory made 0700, since it holds the viewer's password
  hashes), with SQLite's `-wal` and `-shm` beside it while it is in use;
  `LEDGER_JOURNAL` names another file (tests, a sandbox). `ledger new
  PATH --goal … --title … --short …` adds a ledger to it and refuses an
  address a live ledger holds; every other command writes rows of it. It
  holds each ledger's items, the events that changed them, the stall
  counter (`beat_line`, `beat_count`, `beat_session`, on the ledger's row,
  written by `check` without `--peek`, and only by the ledger's owning
  session), the viewer's inbox entries and takes, a
  mockup's files as blobs, and sesam's tables (users, invitations,
  passkeys), the waker's tables (`sessions`, `session_ledgers`,
  `session_stops`, `wakes`), and `outcomes`, the countable rows of what
  the practice did (a refusal, a flag on or off, a Stop hook's verdict, a
  close summary, a status label, an event of a threads mechanism).
  Nothing of a ledger is written outside it: no file beside a
  ledger's address,
  nothing under a project's `.claude/`, so nothing of a ledger is
  git-tracked. A `--dry-run` prints a diff made from two temporary
  files, removed when it ends.
- **Closed ledgers** stay in the journal with `closed_at` set; the
  address is free again, and `new --carry` reads their noticed lines.
- **Records beside the journal**, in its directory, one per session id
  unless noted: `edits/ID` (the paths edit-record appends) and
  `edits/ID.sent` (the digest uncommitted sent), `heads/ID`
  (commit-record), `status/ID` (status-stop), `dispatches/ID`
  (brief-piece's writing dispatches), `skill_calls/ID` (skill-gate, empty:
  its presence says the skill was invoked), `delegates/ID` (delegate-seen),
  `viewer/probe` (the last health probe, shared by the sessions) and
  `viewer/up/ID` (the user's word that the viewer is up, empty; one per
  session, removed when another is written once untouched for seven days),
  `pushes` (word-gate, one line per repository and remote), `grant_uses/ID`
  (word-gate, the push or merge uses of a standing grant that commit-record
  files once the command went through). Each is replaced whole through a temporary
  name, except the three a hook appends to, `edits/ID`, `dispatches/ID`
  and `delegates/ID`; the viewer reads the `delegates/` files touched in
  the last seven days.
- **Backups**, beside the journal, mode 0600, made by `purge`, `vacuum`
  and `prune-pictures` before they change it:
  `journal.db.before-purge-L<n>-STAMP`, `journal.db.before-vacuum-STAMP`
  and `journal.db.before-prune-STAMP` (`STAMP` is `YYYYmmdd-HHMMSS`);
  one that exists is never overwritten.
- **The viewer's own files**: `tmp/puma.pid` in the checkout (made by
  `config/puma.rb`; `rake clean` removes `tmp`, and so does `rake
  clobber`, which adds nothing to it), and in the `tls_dir`
  setting's directory (mode 0700) `key.pem` and `cert.pem` from `rake
  tls:cert`, `root.pem` when the authority gives a root, `account.pem`
  of an `acme` authority and, for its answers, a `challenge/` directory
  (0700); a key, certificate or root is made 0600 under a temporary name
  and renamed.
- **The user's Claude settings**: `rake waker:install` writes
  `~/.claude/settings.json` (`SETTINGS` names another) and its
  `settings.json.bak-waker`.

Read only:

- The `journal-write` and `heartbeat` hooks read no file, only the
  command and the output in the hook payload.
- `delegate-seen` reads and appends its session's `delegates/ID` and
  opens no journal.
- `brief-constraints`, `brief-piece`, `finish`, `inbox`, `status-stop`, `ask-capture`, `one-list` and
  `session-start` open the
  journal read-only (a missing file means no ledgers, and the hook
  passes) and read the live ledgers whose address is directly under the
  session's directory, its `.claude/` or its scratch directory, and
  nowhere else: a ledger addressed in a subdirectory passes
  `bin/ledger`, but no hook sees it. `session-start` also shows the
  resume view (at most 10 000 characters across the session's ledgers:
  status line, Goal blocks, Constraints, open questions, pieces in
  flight), at a start, a resume and a compaction; any error is a silent
  exit 0, a start hook never blocks a session.
- The viewer reads the journal through `Ledger::Read`, and writes inbox
  entries, the waker's switch, sesam's tables (a sign-in, an
  invitation) and nothing else;
  its settings are `config/app.rb`, with local overrides in
  `~/.config/ledger-viewer/app.local.rb` (`config/app.local.rb.example`
  shows the form).

No gate writes a ledger. The record hooks write only through `bin/ledger`:
`commit-record` files the commits a piece landed and the uses of a standing
grant (`piece --commits`, `allow --used`). `session-start` writes `sessions`
and `session_ledgers`, `stamp` writes `session_stops`, both only when the
journal and those tables exist.

- `bin/ledger-waker` reads the journal and `config/doorbell.json`,
  writes `wakes` and moves a
  session's record to a copy's id; `--probe` writes
  `config/doorbell.json` and the files of its scratch session under
  `~/.cache/ledger-waker-probe`, and reads `~/.claude.json` for that
  directory's trust alone.

## Settings and environment

The viewer's settings are Ruby hashes: `config/app.rb`, then
`~/.config/ledger-viewer/app.local.rb` (or the file `$LEDGER_VIEWER_LOCAL`
names), which wins on any key. A key outside this table is refused
(`lib/ledger_viewer/config.rb`, `KEYS`).

| Key              | Default                       | Meaning               |
| ---------------- | ----------------------------- | --------------------- |
| `bind`           | `tcp://127.0.0.1:4590`        | puma's addresses      |
| `lan`            | `[]`                          | no-sign-in networks   |
| `prefix`         | `""`: the root                | the path served under |
| `proxies`        | `[]`                          | trusted proxies       |
| `origin`         | `nil`                         | the proxy's origin    |
| `tls_dir`        | `~/.config/ledger-viewer/tls` | certificate directory |
| `session_days`   | `30`                          | sign-in lifetime      |
| `session_secret` | none: 32 characters at least  | signs the sessions    |
| `tls`            | `nil`: plain http             | the authority, a Hash |

`session_days` is a number of days. `tls` takes `ca`, `protocol` and
`root`, and `names` to replace the bound addresses as what the certificate
must name (`config/app.local.rb.example`).

The environment variables the code reads, each with the value used when
it is unset:

- `LEDGER_JOURNAL`: the journal file, `~/.local/state/orchestration/journal.db`.
- `LEDGER_SQLITE`: the program `stamp` and the other hooks that start
  without the bundle write through, `/usr/local/bin/sqlite3`.
- `LEDGER_STALL_MINUTES`: minutes without an event before an `out` piece
  is `stalled:`, 60; a value that is not a whole number above 0 is refused.
- `LEDGER_READY_LIMIT`: minutes a ready piece may stay planned before it
  is `unsent`, 120; read like the stall budget.
- `LEDGER_WAKER_IDLE_MINUTES`: minutes a session's last turn must be old
  before a wake, 10; a whole number of 1 or more.
- `LEDGER_RUBY`: the launchers' interpreter (`bin/ledger`,
  `bin/ledger-waker`), else `/usr/local/bin/ruby` when executable, else
  `ruby` on the path.
- `LEDGER_VIEWER_LOCAL`: the viewer's local settings file,
  `~/.config/ledger-viewer/app.local.rb`; `rake check:pre-flight` reads
  it too.
- `LEDGER_VIEWER_URL`: the viewer's health URL for `viewer-status` and
  the status line, as given; unset, it is built from the settings (the
  first `bind` address, `https` when `tls` is set, under `prefix`, then
  `/health`). `off` asks for no probe: `viewer-status` says `viewer
  unknown`, the status line says nothing, and the suites set it so that
  no test reaches a viewer.
- `LEDGER_MOCKUP_TTL`: seconds a mockup key lives, 3600, read at boot.
- `CLAUDE_CODE_SESSION_ID`: the session a write is attributed to
  (`session:ID`; unset, the actor is `cli`), the session whose beat
  `check` counts and whose claim `piece` reads, and whose transcript is
  found; `--session ID` overrides it on `piece`.
- `CLAUDE_CONFIG_DIR`: where the transcripts are looked for under
  `projects/`, `~/.claude`.
- `CLAUDE_CODE_MESSAGING_SOCKET`: the socket `session-start` records for
  the waker; unset, none is recorded.
- `CLAUDECODE`: set and not empty, the commit hook refuses a commit
  without a green verdict; unset, it warns.
- `DEBUG=1` to edit (the real exception page, request logging) and
  `PRODUCTION=1` to serve (`bin/ledger-viewer` sets `RACK_ENV=production`);
  neither is the default, and both together is refused by the launcher,
  `rake server:start` and the library.
- `APP_ENV`, `RACK_ENV`: the mode `rake check:pre-flight` names, `APP_ENV`
  first, else `RACK_ENV`, else `development`.
- `SCREEN`, `TMUX`: a session name; `rake server:start` then starts the
  viewer detached in it. Both together is refused; tmux's own `TMUX`
  (a path with commas) is not a request.
- `NAME`: who `rake user:invite` and `rake user:remove` act on; refused
  unset.
- `SETTINGS`: the file `rake waker:install` and `waker:uninstall` edit,
  `~/.claude/settings.json`.
- `FORCE=1`: `rake tls:cert` asks the authority again though the
  certificate is good.
- `BASE`, `FILES`, `BROWSER`: `rake gate:partial` (Tests, below), `HEAD`,
  the diff, `chrome`.
- `PATH`: where `rake check:pre-flight` looks for the external tools.

The rake tasks of `rake -T` that the sections above do not name:

| Task                      | Does                                        |
| ------------------------- | ------------------------------------------- |
| `rake check`              | every `check:*` task                        |
| `rake check:pre-flight`   | gems, configuration, tools, addresses       |
| `rake check:certificates` | the certificate: present, matching, current |
| `rake server:status`      | is it running, and with what settings       |
| `rake tls:cert`           | ask the authority for the certificate       |
| `rake tls:root`           | the fingerprint of an own authority's root  |
| `rake user:list`          | users: password, passkeys, open invitation  |
| `rake user:remove`        | a user, their passkeys and sessions         |

## Tests

The gate is `low-priority bundle exec rake`, which runs
`bin/gate-run.sh run`: the steps of `.gate`, in order, on an export of the
git index (not the working copy): the house rubocop rules with this
project's deltas in `.rubocop.local.yml`, the minitest suite under
`test/`, then the Chrome and the Firefox runs of `test/browser_run.rb`
when the staged change (`git diff --cached HEAD`) touches
`lib/ledger_viewer`, `views` or `public`. A step passes on exit status 0
only; every step runs, and the run's log (named on its last line) holds
all of their output. `rake test` and `rake rubocop` run either step alone.

**The gate.** `bin/gate-run.sh` is the shelf's copy (`.vendored-assets`;
its header documents `.gate`, `.gate-env` for the environment key and
`.worktreeinclude` for the ignored inputs the export links in). A green
full run files `TREE ENV GATE green DATE` in `gate/verdicts` under the
repository's common git directory, beside `gate/runs`, one line per run;
a tree already green is not run again. The commit is one command line:
`bin/gate-run.sh run && bin/gate-run.sh require && git commit -F msg`,
`require` exiting 0 only for a tree whose full run was green under this
gate and this environment, so an index changed after the run, another
`.gate` or another tool version has no verdict. The ledger reads the same
verdict through `lib/ledger/gate_stamp.rb`, which runs `require`.

`ledger githook install PATH` makes the verdicts count: its pre-commit
hook passes a commit whose staged tree has a green verdict. Otherwise, from a
Claude session (`CLAUDECODE` set in the environment) it refuses the
commit with one sentence naming the gate; by hand it prints one warning
line and lets the commit through. The hook lives in `.git/ledger-hooks`
(core.hooksPath pointed there, the repository's other hooks linked into
it and its own pre-commit hook chained), or, when the repository's own
config already sets core.hooksPath, in that directory beside the
pre-commit hook it chains as `pre-commit.ledger-previous`; a path set in
global or system config is refused. `ledger githook uninstall PATH`
puts the previous state back; both are idempotent. Nothing installs a
hook by itself: the tests use scratch repositories only.

`rake gate:partial` is the edit loop's gate, over what changed since
`HEAD` and the untracked files (`BASE=ref` for another commit, or
`FILES="a b"` instead of the diff). It runs:

- **Tests**: each changed test, and the tests named after a changed
  file (`derive.rb` → `derive_test.rb`) or requiring it. A viewer file
  no test names (`lib/ledger_viewer/`, `views/`, `public/`) gets every
  test that loads `test_helper`, since those load the whole app.
- **Rubocop**: on the changed Ruby files, under the same rules.
- **A browser check**: when a page file changed, Chrome by default
  (`BROWSER=firefox|both|none`).

It names the changed `lib/ledger` files no test names rather than
passing them over. It is not the gate: a test can depend on a file
without naming it, so `rake` and both browser checks decide before a
commit.

```text
test/
├── test_helper.rb       a viewer over a sandbox: LEDGER_JOURNAL, the local
│                        config and the certificate directory all in a
│                        temporary directory; nothing reaches the real ones
├── ledger/              the engine, one directory per part of lib/ledger
│   ├── journal_test.rb, write_test.rb, lock_test.rb, claim_test.rb
│   │                    the journal, the write path (events, counters, a
│   │                    worse check rolling back), a second real writer
│   │                    refused after the timeout, the claim of a piece
│   ├── derive_test.rb   ready, stalled, awaiting, asked since, the
│   │                    status line as exact strings
│   ├── checks/          one failing case per rule of `check`
│   ├── commands/        each word of bin/ledger: output, refusals,
│   │                    --dry-run, the new id on the first line
│   ├── hooks/           each hook run on a payload: heartbeat,
│   │                    brief-constraints, journal-write, the Stop hooks,
│   │                    session-start and its resume view; every test
│   │                    checks the hook wrote no event; the session and
│   │                    stamp records of the waker
│   ├── waker_test.rb    the waker's pass with a fake socket and a stubbed
│   │                    claude: once, the budget, off, a stall, resume
│   ├── waker_main_test.rb  the version guard, the probe's trust refusal
│   ├── waker_install_test.rb, waker_loop_test.rb
│   │                    `rake waker:install` on a settings file of its
│   │                    own, the forever loop against a stub claude
│   ├── cli_test.rb, help_notes_test.rb
│   │                    the dispatch and the launcher, what help says of
│   │                    the writers
│   ├── githook_test.rb, githook_check_test.rb, gate_stamp_test.rb
│   │                    the pre-commit hook, its check, the gate verdicts
│   ├── *_migration_test.rb  the migrations that move data
│   ├── render/          show's Markdown per item kind, JSON v1
│   ├── text/            the title, picker, awaits, risk and option rules
│   ├── inbox_test.rb    entries, the take, --wait and --follow timing
│   ├── pictures_test.rb mockups as blobs, the types, the picking rule
│   └── read_test.rb     the JSON v1 reader and its refusal of an unknown
│                        schema
├── *_test.rb            the viewer (lib/ledger_viewer): the pages, the
│                        index, sends and their token, origin and sign-in
│                        checks, the inbox, the mockup route, the
│                        events stream, the links page, the waker's
│                        switch and wakes, configuration
├── browser/viewer.cjs   the page script and CSS in Chrome and Firefox:
│                        drafts kept, required choice, status fold, Close
│                        word, pane and window, quote, Cancel focus, a
│                        send collapsing into its Sent row and moving on to
│                        the next card, no reload of a ledger page, the
│                        paused-stream status, the tray of batch mode
├── browser/*.cjs        the other page checks, one script per area
│                        (builds, choices, gates, groups, keys, long, loop,
│                        meters, moved, pane, risk, sign_in,
│                        threads, threads_answers, threads_parents, ties, ...), each
│                        on a ledger of its fixture in test/support
├── support/             the fixtures and helpers the tests share
├── browser_pages.cjs, browser_session.cjs
│                        what browser_run.rb hands the browsers: the pages
│                        to open, the signed-in session cookie
└── browser_run.rb       runs the browser checks, below
```

`bundle exec ruby test/browser_run.rb` runs the browser checks against
the viewer in Chrome and Firefox: the fixture loaded into a sandbox
journal, the app on a free port over it, a user made and signed in. It
needs node and playwright-core and the browsers, and says what it skips
and exits 0 without them. `PLAYWRIGHT_CORE` (default
`~/node_modules/playwright-core`), `CHROME` (`/usr/local/bin/chrome`) and
`FIREFOX` (`/usr/local/bin/firefox`) name them; `ONLY=chrome|firefox` runs
one browser; `KEYS=1`, `PANE=1` or `CHECK=tag,tag` run only the
key-renewal check, the pane separator check or the named own-ledger
checks; `LAN=1` runs without signing in.

Every test points `LEDGER_JOURNAL` at a file in a temporary directory,
so none touches the real journal.

## Known shortfalls

- `check` checks shape, not truth: a paraphrased goal in quote marks
  passes.
- `journal-write` reads the words of a command; a script run from a
  file that writes the journal is beyond it.
- `ruby` on PATH from the Linux side is another build without the
  bundle's native sqlite3, so the launcher's last fallback fails there;
  `/usr/local/bin/ruby` or `$LEDGER_RUBY` is what the hooks use.
