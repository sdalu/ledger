# frozen_string_literal: true

require "ledger/commands/action_take_write"
require "ledger/commands/piece_announce"
require "ledger/commands/piece_builds"
require "ledger/commands/piece_by"
require "ledger/commands/piece_commits"
require "ledger/commands/piece_diff"
require "ledger/commands/piece_doing"
require "ledger/commands/piece_ready"
require "ledger/commands/piece_flags"
require "ledger/commands/piece_gates"
require "ledger/commands/piece_handback"
require "ledger/commands/piece_hold"
require "ledger/commands/piece_report"
require "ledger/commands/piece_word_scope"
require "ledger/commands/tree_flags"
require "ledger/series_consume"
require "ledger/text/awaits"
require "ledger/text/risk"
require "ledger/text/title"

module Ledger
    module Commands
        # `piece PATH new|P<n> [--status --route --title --what --context
        # --done-when --evidence --after --for --problem --risk --plan
        # --scope --awaits
        # --verified-by --session --by --cause --until --no-picture
        # --picture-pending --picture-holds --no-commit --builds
        # --obsoleted-by --commits --uncommits --[no-]irreversible --gate
        # --report --hold --diff [PATH] --doing]`:
        # add a piece or change one; `--status deferred --until
        # CONDITION` defers it; `--by X<n>` writes the decision's
        # led_to edge to it, `--status out` claims it for the session
        # (U12), `--status planned` on a piece out or back records its
        # return with `--cause`, `--no-picture WHY` says why it needs no
        # before/after, `--picture-pending WHY` that its picture is being
        # redrawn (the next `mockup --piece` clears it, as does ''),
        # `--picture-holds WHY` that the picture still shows it after a
        # change, as of this write, `--no-commit WHY` that its work is
        # deliberately left uncommitted ('' clears it); `--builds
        # O<n>[,O<n>...]` that it builds open questions, `--status obsolete
        # --obsoleted-by P<n>` that another piece replaces it
        # (PieceBuilds); `--commits SHA[,SHA...]` appends the commits
        # that landed it, `--uncommits SHA[,SHA...]` takes some off
        # (PieceCommits); `--irreversible` that its step
        # cannot be taken back (`--no-irreversible` clears it); `--gate
        # "NAME: STATE (DETAIL)"` a gate's state (PieceGates), `--report
        # FILE` a helper's report (PieceReport); `--hold WHY` that a
        # planned piece is held back on purpose ('' clears it; any other
        # status does); `--diff` captures the staged diff of the
        # project, or of the worktree PATH, as `--awaits commit` does
        # (PieceDiff);
        # `--parent CODE`, `--next TEXT` and `--return TEXT` set its place
        # in the tree (TreeFlags);
        # `--announce FILE` records a dispatch's ANNOUNCE block
        # (PieceAnnounce), `--status back --handback` a delegate's
        # hand-back (PieceHandback); `--doing STEP` the step the session
        # itself is working a piece out at ('' clears it; any status but
        # out does).
        class Piece < CLI::Command
            include ActionTakeWrite
            include PieceFlags
            include PieceHandback
            include TreeFlags

            USAGE = "PATH TARGET"
            SYNOPSIS = "PATH new|P<n> [--FIELD VALUE...]"
            SUMMARY = "add a piece or change one: status, route, links, the " \
                      "word it awaits"
            ID = /\AP[1-9]\d*\z/
            # Each flag and what its value is, as the help says it.
            FLAGS = {
                "status" => "planned, out, back, verified, blocked, dropped, " \
                            "deferred, obsolete or kept: REASON",
                "route" => "who does it: MODEL, effort: E[, skills: S], " \
                           "or peer: SESSION",
                "title" => "a short name, at most 60 characters",
                "what" => "the detail: what it covers",
                "context" => "where it sits, what is seen, why; '' clears it",
                "done-when" => "how its finish is checked",
                "evidence" => "what showed it verified",
                "after" => "P<n>,... it waits for",
                "for" => "D<n>,... the criteria it serves",
                "problem" => "what is wrong or missing, for an awaited word",
                "risk" => "N/10 — what is at stake",
                "plan" => "what will be done on the word",
                "scope" => "commit = what it authorises | deploy = ...",
                "awaits" => "start, commit, deploy, push, merge or " \
                            "other (what)",
                "verified-by" => "who checked it: me, a route, peer: SESSION",
                "session" => "who claims an out ($CLAUDE_CODE_SESSION_ID)",
                "by" => "X<n>, the decision that led to it",
                "cause" => "why a piece out or back goes back to planned: " \
                           "brief, split, depth, contract or env",
                "until" => "the event a deferred piece waits on, with " \
                           "--status deferred",
                "picture-pending" => "why its picture is being redrawn; " \
                                     "'' clears it",
                "picture-holds" => "why its picture still shows it after " \
                                   "a change; '' clears it",
                "builds" => "O<n>[,O<n>...], the open questions it " \
                            "builds; none clears",
                "obsoleted-by" => "P<n>, the piece that replaces it, with " \
                                  "--status obsolete",
                "commits" => "SHA[,SHA...], 7-40 hex digits, appended to " \
                             "the commits that landed it",
                "gate" => "NAME: STATE (DETAIL), STATE one of queued, " \
                          "running, passed, failed; a name's later state " \
                          "replaces it",
                "hold" => "why a planned piece is held back (a P<n> in it " \
                          "releases it once that piece settles); '' clears it"
            }.freeze

            private

            def flags(parser)
                FLAGS.each do |name, what|
                    parser.on("--#{name} VALUE", what) { @opts[name] = it }
                end
                special_flags(parser)
                dry_run(parser)
            end

            def run(path, target)
                return handback(path, target) if @opts.key?("handback")
                return announce(path, target) if @opts.key?("announce")

                refuse("the target is `new` or P<n>") unless
                    target == "new" || ID.match?(target)
                result = save(path, target, session)
                lines = [Render::Markdown.line(result.after, result.value)]
                emit(result, path, first: first(target, result), lines:)
                told(result, target)
                series(result)
                0
            end

            # What the write says after its status line.
            def told(result, target)
                landed(result, target)
                released(result, target)
            end

            # `hold released: P2 is verified` after a `--hold` that the
            # pieces it names already cleared.
            def released(result, target)
                return if result.dry || target == "new" ||
                          @opts["hold"].to_s.strip.empty?

                n = target.delete_prefix("P").to_i
                line = PieceHold.released(result.after, n)
                @out.puts line if line
            end

            # The tree action the viewer sent that this write files: a
            # piece opened under its parent (OWN nil), parked, done or
            # moved.
            def acting(own)
                return piece_action(own) if own

                act("open-here", tree[:parent]) if tree[:parent]
            end

            def piece_action(code)
                case @opts["status"]&.strip
                when "deferred"
                    act("park", code, "trigger" => tree[:trigger]) if
                        tree[:trigger]
                when "verified" then act("done-and-back", code)
                else act("re-parent", code, "parent" => tree[:parent]) if
                    tree[:parent]
                end
            end

            def act(action, item, fields = {})
                ActionTake::Acting.new(action:, item:, fields:)
            end

            # `now ready: P<a>, P<b>` after the status line of a landing
            # (--commits) that frees started pieces; nothing when none.
            def landed(result, target)
                @diff&.say(@out)
                return if result.dry || target == "new" || @opts["commits"].nil?

                n = target.delete_prefix("P").to_i
                names = PieceReady.names(result.after, n)
                @out.puts "now ready: #{names.join(", ")}" unless names.empty?
            end

            # What the series word did at an await, said and recorded.
            def series(result)
                @out.puts @series.said if @series&.said
                @series&.record(result, journal.path, err: @err)
            end

            # One dispatch's assessment: no checked item changes, so the
            # write names none and a failure the piece had already stands.
            def announce(path, target)
                record = PieceAnnounce.new(@opts, target, session)
                record.block
                write(path) { record.call(it, path) }
                @out.puts "assessment recorded on #{path} #{target}"
                0
            end

            # What a write prints first: a new piece's id, or whom a claim
            # was taken from.
            def first(target, result)
                return result.value if target == "new"
                return unless @opts["claim"]

                "claimed: #{target} from #{@previous || "no one"}"
            end

            def save(path, target, who)
                writer = nil
                @diff = PieceDiff.take(@opts, Address.parse(path).place)
                result = write(path,
                               own: (target unless target == "new")) do |chg|
                    writer = PieceWriter.new(chg, journal.db, @opts, who, @diff)
                    writer.call(target, Address.parse(path))
                end
                @previous = writer.previous
                @series = writer.series
                result
            end

            # U12: the session an `out` is claimed for; Change#status
            # refuses an `out` without one.
            def session
                id = @opts["session"] || ENV.fetch("CLAUDE_CODE_SESSION_ID",
                                                   nil)
                id unless id.to_s.strip.empty?
            end
        end

        # The rows one `piece` command changes: the piece, its links, its
        # awaited words and their scope, the led_to edge of `--by`, the
        # claim of `--status out`, and the return of `--cause`.
        class PieceWriter
            # The flag of each piece_links kind and the column it fills.
            LINKS = { "after" => %w[P after_id],
                      "for" => %w[D criterion_id] }.freeze

            def initialize(change, db, opts, session, diff = nil)
                @change = change
                @db = db
                @opts = opts
                @session = session
                @diff = diff
            end

            # -> the piece's visible id, once every row is written.
            def call(target, address)
                old = prior(target, address)
                row = checked(old)
                id = save(old, row)
                links(id)
                words(id, row)
                commits = beside(id)
                claim(id, row)
                returned(id, row)
                Expiry.record(@change, @db, id, old&.dig(:status), commits)
                @change.own
            end

            # The holder a `--claim` took the piece from.
            def previous = @reclaim&.previous

            # The series word the write consumed or left waiting, nil when
            # it touched none.
            attr_reader :series

            private

            # The awaited words and their scope, then the commit word of a
            # series naming the piece, consumed when the write makes it
            # await commit under a green gate stamp.
            def words(id, row)
                PieceWords.new(@change, @db, id).sync(row.awaits, row.scopes)
                return unless @opts.key?("awaits")

                @series = SeriesConsume.new(@change, @db, id, @diff)
                @series.call(row.awaits)
            end

            # The piece before the write (nil for a new one); a --claim is
            # checked against it before anything is written.
            def prior(target, address)
                old = target == "new" ? nil : find(target, address)
                @reclaim = PieceClaim.new(old, @opts, @session) if
                    @opts["claim"]
                old
            end

            # The row the flags make, once no field the user's word covers
            # is changed.
            def checked(old)
                awaits = PieceWords.listed(@db, old, :awaits)
                scopes = PieceWords.listed(@db, old, :scopes)
                row = PieceRow.new(old, @opts, awaits:, scopes:, db: @db)
                PieceWordScope.new(@change, @db, old, @opts)
                              .check(awaits, row.awaits, scopes)
                row
            end

            def find(target, address)
                @change.resolve(target).last
            rescue Unknown
                raise Refused, "no #{target} under Pieces in #{address}"
            end

            def save(old, row)
                columns = row.columns(at: @change.at)
                builds = PieceBuilds.new(@change, @db, old, @opts)
                columns.merge!(builds.columns)
                id = old ? update(old, columns) : insert(columns)
                builds.write(id)
                id
            end

            def insert(columns)
                n = @change.next_id("P")
                @change.own = "P#{n}"
                @change.insert(:pieces, n:, **columns)
            end

            def update(old, columns)
                @change.update(:pieces, old[:id], **columns)
                old[:id]
            end

            def links(id)
                LINKS.each do |flag, (letter, column)|
                    next unless @opts.key?(flag)

                    @db[:piece_links].where(piece_id: id, kind: flag)
                                     .select_map(:id)
                                     .each { @change.delete(:piece_links, it) }
                    ids(flag, letter).each_with_index do |ref, position|
                        insert_link(id, flag, position, column => row_of(ref))
                    end
                end
            end

            def insert_link(id, kind, position, target)
                @change.insert(:piece_links, piece_id: id, kind:, position:,
                                             **target)
            end

            def ids(flag, letter)
                @opts[flag].split(/[,\s]+/).reject(&:empty?).each do |ref|
                    next if ref.start_with?(letter)

                    raise Refused, "--#{flag} takes #{letter} ids, not #{ref}"
                end
            end

            def row_of(ref) = @change.resolve(ref).last[:id]

            # What a piece takes besides its own columns: the decision of
            # `--by`, the commits of `--commits` and `--uncommits`, the gate
            # of `--gate`, the report of `--report`; -> the commits added.
            def beside(id)
                PieceHold.new(@change, @db, @opts).check(id)
                PieceBy.new(@change, @db, @opts).link(id)
                commits = PieceCommits.new(@change, @db, @opts).write(id)
                PieceGates.new(@change, @db, @opts).record(id)
                PieceReport.new(@change, @db, report).store(id)
                @diff&.store(@change, @db, id)
                commits
            end

            def report
                file = @opts["report"] or return

                PieceReport.read(file)
            end

            def claim(id, row)
                @change.status(id, "out", session: @session) if row.claim?
                @reclaim&.apply(@change, id)
            end

            # The return a `--status planned` from out or back records,
            # in the write's event.
            def returned(id, row)
                from = row.returning or return
                @change.insert(:piece_returns, piece_id: id, from_status: from,
                                               cause: row.cause)
            end
        end

        # `piece P<n> --claim`: an out piece's claim moves to this session,
        # its status untouched, so no return is recorded and no transition
        # reaches stats. A session that resumes another's work uses it;
        # planned then out stays a return and needs its cause.
        class PieceClaim
            # The holder the claim was taken from.
            attr_reader :previous

            def initialize(old, opts, session)
                refuse!(old, opts, session)
                @previous = old[:claimed_by]
                @session = session
            end

            def apply(change, id)
                change.update(:pieces, id, claimed_by: @session)
            end

            private

            def refuse!(old, opts, session)
                fail!("--claim takes over a piece out, not a new one") unless
                    old
                fail!("--claim keeps the status: drop --status") if
                    opts.key?("status")
                fail!("--claim needs a session id") unless session
                return if old[:status] == "out"

                fail!("P#{old[:n]} is #{old[:status]}, not out: nothing " \
                      "to claim")
            end

            def fail!(message) = raise(Refused, message)
        end

        # The awaited words of one piece and their scope lines, written as
        # the lists a `piece` command asks for.
        class PieceWords
            def self.rows(db, table, id)
                db[table].where(piece_id: id).order(:position, :id).all
            end

            # [[word, what]] of the piece's awaits or [[word, text]] of its
            # scope, as stored; [] for a new piece.
            def self.listed(db, old, kind)
                return [] unless old

                table, column = { awaits: %i[piece_awaits what],
                                  scopes: %i[piece_scopes text] }.fetch(kind)
                rows(db, table, old[:id]).map { [it[:word], it[column].to_s] }
            end

            def initialize(change, db, id)
                @change = change
                @db = db
                @id = id
            end

            def sync(awaits, scopes)
                sync_awaits(@id, awaits)
                sync_scopes(@id, scopes)
            end

            private

            def rows(table, id) = PieceWords.rows(@db, table, id)

            # The awaited words as WORDS lists them; a row whose word
            # stays keeps its insert event, so its wait keeps its age.
            def sync_awaits(id, words)
                old = rows(:piece_awaits, id)
                words.each_with_index do |(word, what), position|
                    what = nil if what.to_s.empty?
                    row = old.find { it[:word] == word && it[:what] == what }
                    next await(id, position, word, what) unless row

                    old.delete(row)
                    move(:piece_awaits, row, position)
                end
                old.each { @change.delete(:piece_awaits, it[:id]) }
            end

            def await(id, position, word, what)
                @change.insert(:piece_awaits, piece_id: id, position:, word:,
                                              what:)
            end

            def move(table, row, position)
                return if row[:position] == position

                @change.update(table, row[:id], position:)
            end

            def sync_scopes(id, pairs)
                old = rows(:piece_scopes, id)
                return if old.map { [it[:word], it[:text]] } == pairs

                old.each { @change.delete(:piece_scopes, it[:id]) }
                pairs.each_with_index do |(word, text), position|
                    @change.insert(:piece_scopes, piece_id: id, position:,
                                                  word:, text:)
                end
            end
        end

        # The flags of `piece` that set one column or a few, each applied
        # to @row from @opts; a value that is not the column's shape is
        # refused.
        module PieceFlags
            STATUSES = %w[planned out back verified blocked dropped
                          deferred obsolete].freeze
            UNTIL = "--status deferred needs --until CONDITION: the event " \
                    "the piece waits on"
            UNTIL_ALONE = "--until goes with --status deferred"
            OBSOLETE = "--status obsolete needs --obsoleted-by P<n>: the " \
                       "piece that replaces it"
            OBSOLETED_ALONE = "--obsoleted-by goes with --status obsolete"
            SKILL = '[\p{Word}.:-]+'
            MODEL = Regexp.new(
                "\\A(haiku|sonnet|opus|fable), " \
                "effort: (low|medium|high|xhigh|max)" \
                "(?:, skills: (#{SKILL}(?:, #{SKILL})*))?\\z"
            )
            PEER = /\Apeer: ([\p{Word}.-]+)\z/
            NO_ROUTE = { model: nil, effort: nil, skills: nil,
                         peer: nil }.freeze
            PROSE = { "context" => :context, "done-when" => :done_when,
                      "evidence" => :evidence, "problem" => :problem,
                      "risk" => :risk, "plan" => :plan,
                      "verified-by" => :verified_by,
                      "picture-pending" => :picture_pending,
                      "picture-holds" => :picture_holds,
                      "no-commit" => :no_commit, "hold" => :hold }.freeze
            HOLD_PLANNED = "--hold holds a planned piece: any other " \
                           "status clears it"
            ROUTE = "--route (`sonnet, effort: medium[, skills: c]` or " \
                    "`peer: SESSION`) or --status 'kept: REASON'"

            private

            def refuse(message) = raise(Refused, message)

            # The title and the detail, each set on its own.
            def what
                return unless @opts.key?("title") || @opts.key?("what")

                title = @opts.fetch("title", @row[:title]).to_s.strip
                detail = @opts.fetch("what", @row[:detail]).to_s.strip
                titled(title, detail)
                @row.merge!(title:, detail: (detail unless detail.empty?))
            end

            def titled(title, detail)
                why = Text::Title.problem(title) ||
                      Text::Title.detail_problem(detail)
                refuse(why) if why
            end

            def prose
                PROSE.each do |flag, column|
                    next unless @opts.key?(flag)

                    value = @opts[flag].strip
                    @row[column] = value.empty? ? nil : value
                end
                @row[:risk_rating] = @row[:risk] &&
                                     Text::Risk.rating(@row[:risk]).first
            end

            # Whether the piece's step cannot be taken back.
            def irreversible
                return unless @opts.key?("irreversible")

                @row[:irreversible] = @opts["irreversible"]
            end

            def route
                value = @opts["route"]&.strip or return
                @row.merge!(NO_ROUTE)
                if (match = MODEL.match(value))
                    @row.merge!(model: match[1], effort: match[2],
                                skills: match[3])
                elsif (match = PEER.match(value))
                    @row[:peer] = match[1]
                elsif !value.empty?
                    refuse(ROUTE)
                end
            end

            # Any status but deferred clears the condition `--until` set.
            def status
                word = stated or return
                if word.start_with?("kept:")
                    kept(word.delete_prefix("kept:").strip)
                elsif word == "deferred" then deferred
                elsif STATUSES.include?(word)
                    @row.merge!(status: word, kept_reason: nil, until: nil)
                else
                    refuse("--status #{word}: one of " \
                           "#{STATUSES.join(", ")}, or 'kept: REASON'")
                end
            end

            # The status given, stripped; `--until` is refused without
            # `--status deferred`.
            def stated
                word = @opts["status"]&.strip
                refuse(UNTIL_ALONE) if @opts.key?("until") && word != "deferred"
                obsoleted(word)
                word
            end

            # --status obsolete and --obsoleted-by go together; the piece
            # it names is resolved in the write (PieceBuilds).
            def obsoleted(word)
                given = @opts.key?("obsoleted-by")
                refuse(OBSOLETED_ALONE) if given && word != "obsolete"
                refuse(OBSOLETE) if word == "obsolete" &&
                                    @opts["obsoleted-by"].to_s.strip.empty?
            end

            def kept(reason)
                refuse("--status 'kept: REASON' says why") if reason.empty?
                @row.merge!(status: "kept", kept_reason: reason, until: nil)
            end

            def deferred
                condition = @opts["until"].to_s.strip
                refuse(UNTIL) if condition.empty?
                @row.merge!(status: "deferred", kept_reason: nil,
                            until: condition)
            end
        end

        # The picture flags of `piece`: why it needs none, and whether the
        # picture is being redrawn or still holds, never both in one
        # write.
        module PiecePicture
            # The columns a write sets, `picture_holds_at` dated AT when
            # `--picture-holds` gives a why: pictures-fresh measures from
            # then.
            def holds_at(columns, at)
                return columns unless @opts.key?("picture-holds")

                columns.merge(picture_holds_at: (at if columns[:picture_holds]))
            end

            private

            # Why the piece needs no before/after; an empty why is
            # refused, and none is ever cleared.
            def no_picture
                exclusive
                return unless @opts.key?("no-picture")

                why = @opts["no-picture"].strip
                if why.empty?
                    refuse("--no-picture says why the piece needs no " \
                           "picture")
                end
                @row[:no_picture] = why
            end

            def exclusive
                return unless @opts.key?("picture-pending") &&
                              @opts.key?("picture-holds")

                refuse("--picture-pending and --picture-holds are " \
                       "exclusive: the picture is redrawn or it holds")
            end
        end

        # A return: `--status planned` on a piece out or back, which says
        # why with `--cause`; `--cause` on any other change is refused.
        module PieceCause
            CAUSES = %w[brief split depth contract env].freeze
            RETURNED = %w[out back].freeze
            CAUSE_LIST = "one of brief, split, depth, contract or env"

            # The status a return leaves (out or back); nil when the
            # command is no return.
            def returning
                return unless @old && @opts["status"]&.strip == "planned"

                @old[:status] if RETURNED.include?(@old[:status])
            end

            # The cause given, stripped.
            def cause = @opts["cause"]&.strip

            private

            def caused
                return uncaused unless returning

                if cause.to_s.empty?
                    refuse("P#{@old[:n]} goes back to planned from " \
                           "#{returning}: --cause says why, #{CAUSE_LIST}")
                end
                refuse("--cause #{cause}: #{CAUSE_LIST}") unless
                    CAUSES.include?(cause)
            end

            def uncaused
                return unless @opts.key?("cause")

                refuse("--cause is for a return: --status planned on a " \
                       "piece out or back")
            end
        end

        # The pieces columns a `piece` command asks for: the old row, or a
        # new piece's defaults, with each flag given applied; refused when
        # the result breaks a rule a piece keeps. AWAITS and SCOPES are
        # the stored [[word, what]] and [[word, text]] lists.
        class PieceRow
            include PieceFlags
            include PieceDoing
            include PieceCause
            include PiecePicture

            COLUMNS = (%i[status kept_reason until dash title detail
                          risk_rating no_picture irreversible doing] +
                       NO_ROUTE.keys + PROSE.values).freeze
            NEW = COLUMNS.to_h { [it, nil] }
                         .merge(status: "planned", dash: true,
                                irreversible: false).freeze
            VERIFIED = "--status verified needs --verified-by WHO: me, " \
                       "the route that checked it, or peer: SESSION"

            attr_reader :awaits, :scopes

            def initialize(old, opts, awaits:, scopes:, db:)
                @old = old
                @committed = PieceDoing.committed?(db, old, opts)
                @opts = opts
                @row = (old || NEW).slice(*COLUMNS)
                [method(:what), method(:prose), method(:route),
                 method(:status), method(:no_picture),
                 method(:irreversible), method(:hold),
                 method(:doing)].each(&:call)
                words(awaits, scopes)
                complete
            end

            # Whether the command claims the piece (`--status out`).
            def claim? = @opts["status"]&.strip == "out"

            # The columns to write: a claimed piece reaches `out` through
            # Change#status, which checks the holder; any other status set
            # clears the claim. AT dates a `--picture-holds`.
            def columns(at: nil)
                out = holds_at(@row.dup, at)
                if claim?
                    out.delete(:status)
                    out[:status] = "planned" if @old.nil? || kept?(@old)
                elsif @opts.key?("status")
                    out[:claimed_by] = nil
                end
                out
            end

            private

            def kept?(row) = row[:status] == "kept"

            # A hold is on a planned piece; the other statuses clear it.
            def hold
                return unless @row[:status] != "planned"

                refuse(HOLD_PLANNED) if @opts["hold"].to_s.strip != ""
                @row[:hold] = nil
            end

            def obsolete? = @row[:status] == "obsolete"

            # The awaited words and their scope; an obsolete piece awaits
            # none: its replacement does.
            def words(awaits, scopes)
                @awaits = obsolete? ? [] : awaits_of(awaits)
                @scopes = obsolete? ? [] : scopes_of(scopes)
            end

            def awaits_of(stored)
                return stored unless @opts.key?("awaits")

                value = @opts["awaits"].strip
                return [] if value.empty?

                Text::Awaits.parse(value) or
                    refuse("--awaits: #{value}: words of start, commit, " \
                           "deploy, push, merge or other (what)")
            end

            def scopes_of(stored)
                pairs = @opts.key?("scope") ? scope_words : stored
                stray = pairs.map(&:first) - @awaits.map(&:first)
                return pairs if stray.empty?

                awaited = Text::Awaits.label(@awaits)
                awaited = "nothing" if awaited.empty?
                refuse("--scope names #{stray.join(", ")}, which " \
                       "#{@old ? "P#{@old[:n]}" : "the piece"} does not " \
                       "await (awaits: #{awaited})")
            end

            def scope_words
                value = @opts["scope"].strip
                return [] if value.empty?

                Text::Awaits.scope_words(value) or
                    refuse("--scope is `WORD = what it authorises`, parts " \
                           "joined by ` | `")
            end

            # The rules on the whole row, in the order the refusals are tested.
            def complete
                refuse("--title is required for a new piece") unless
                    @row[:title]
                awaiting
                routed
                caused
                refuse(VERIFIED) if @opts["status"]&.strip == "verified" &&
                                    @row[:verified_by].nil?
            end

            # What waits on the user's word is read cold, on a card: it
            # says what is at stake, the risk rated.
            def awaiting
                return if @awaits.empty?

                why = Text::Risk.case_problem(@row[:problem].to_s,
                                              @row[:risk].to_s)
                refuse("a piece awaiting the user's word gives #{why}") if why
            end

            # A kept piece has no route; any other has one.
            def routed
                return @row.merge!(NO_ROUTE) if kept?(@row)

                refuse(ROUTE) unless @row[:model] || @row[:peer]
            end
        end
    end
end
