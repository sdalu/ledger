# frozen_string_literal: true

require "ledger/commands/action_take_write"
require "ledger/commands/decide"
require "ledger/commands/edit_keep"
require "ledger/commands/edit_rows"
require "ledger/commands/goal"
require "ledger/commands/tree_flags"
require "ledger/noticed_keep"

module Ledger
    module Commands
        # `edit PATH ID --text T`: the words of an item that has no writer
        # of its own: a fact's text, a constraint's line, a decision's
        # body, a question's detail, a noticed line (Z<n>); and `edit PATH
        # goal` the latest Goal block's title (--text), In short (--short)
        # and Context (--context), its quote staying the user's words.
        # `--until P<n>:commit|verified` on a fact or a noticed line sets
        # the event that ends it (an empty value clears it), alone or with
        # its words. `--keep WHY` on a noticed line keeps it, with the
        # user's reason (NoticedKeep); `--take N<n>` takes the viewer's
        # `keep` entry it files, or its re-parenting.
        class Edit < CLI::Command
            include ActionTakeWrite
            include EditKeep
            include EditRows
            include Expiring
            include TreeFlags

            USAGE = "PATH ID"
            SYNOPSIS = "PATH ID --text T | goal [--text --short --context]"
            SUMMARY = "reword a fact, constraint, decision, " \
                      "question's detail, noticed line (Z<n>) or the " \
                      "goal's title, short and context (goal)"
            OPTIONS = {
                **EditKeep::OPTION,
                text: ["--text TEXT", "the new words"],
                short: ["--short SENTENCE", "goal: its In short"],
                context: ["--context POINTERS", "goal: its Context"],
                pointer: ["--pointer WHERE", "a fact: where it was found"],
                until: Expiring::OPTION
            }.freeze

            private

            def flags(parser) = dry_run(parser)

            # The keeping or re-parenting of the noticed line the viewer
            # sent.
            def acting(own)
                return keeping(own) if keeping?
                return unless tree[:parent]

                ActionTake::Acting.new(action: "re-parent", item: own,
                                       fields: { "parent" => tree[:parent] })
            end

            def run(path, id)
                return regoal(path) if id == "goal"

                own_flags!(id)
                words = words(id)
                result = write(path, own: id) do |change|
                    change_item(change, id, words) unless words.empty?
                    expire(change, id)
                    keep(change, id)
                end
                emit(result, path, lines: lines(result.after, id))
                0
            end

            # The line as it reads now, and its expiry when --until was
            # given.
            def lines(snapshot, id)
                return [shown(snapshot, id)] unless @opts.key?(:until)

                state = Expiry.state(snapshot, row(snapshot, id))
                [shown(snapshot, id), "until: #{state[:until] || "none"}"]
            end

            def row(snapshot, id)
                return snapshot.noticed.find { "Z#{it[:id]}" == id } if
                    Z.match?(id)

                snapshot.facts.find { "F#{it[:n]}" == id }
            end

            # --until, on a line that is live: done or retired, it has no
            # event left to wait for.
            def expire(change, id)
                return unless @opts.key?(:until)

                table, row = expiring_row(change, id)
                unless Expiry.live?(row)
                    refuse("#{id} is out of the live list: --until has " \
                           "nothing to end")
                end
                expiring(change, table, row[:id])
            end

            def expiring_row(change, id)
                return change.resolve(id) if id.start_with?("F")

                row = journal.db[:noticed].where(ledger_id: change.ledger_id,
                                                 id: id[1..].to_i).first
                refuse("#{id} is not this ledger's") unless row
                [:noticed, row]
            end

            def own_flags!(id)
                keep_flag!(id)
                refuse("--short and --context are the goal's") if
                    @opts.key?(:short) || @opts.key?(:context)
                refuse("--pointer is a fact's") if
                    @opts.key?(:pointer) && !id.start_with?("F")
                refuse("--until is a fact's or a noticed line's") if
                    @opts.key?(:until) && !id.match?(/\A[FZ]/)
            end

            # A fact's text and pointer, either or both; else the text; none
            # when --until is all that was given.
            def words(id)
                given = %i[text pointer].select { @opts.key?(it) }
                return {} if given.empty? &&
                             (@opts.key?(:until) || keeping? || tree?)
                return { text: line(@opts[:text], "--text") } unless
                    id.start_with?("F")

                refuse("a fact takes --text, --pointer or both") if
                    given.empty?
                given.to_h { [it, line(@opts[it], "--#{it}")] }
            end

            def regoal(path)
                edit = GoalEdit.new(@opts) { |text, what| line(text, what) }
                result = write(path, own: "Goal") do |change|
                    edit.apply(change, journal.db)
                end
                emit(result, path, lines: edit.lines(result.after))
                0
            end

            def shown(snapshot, id)
                return Render::Markdown.line(snapshot, id) unless Z.match?(id)

                row = snapshot.noticed.find { "Z#{it[:id]}" == id }
                "#{row[:line]}#{NoticedKeep.mark(row)}"
            end
        end

        # `edit PATH goal`: the latest Goal block's title (--text), In short
        # (--short) and Context (--context), one or more in one write; the
        # quote is the user's and only `goal` appends a revision of it.
        class GoalEdit
            FIELDS = { text: [:title, "Title"], short: [:short, "In short"],
                       context: [:context, "Context"] }.freeze

            # LINE checks one value as a line: (text, what) -> text.
            def initialize(opts, &line)
                given = FIELDS.keys.select { opts.key?(it) }
                fail!("goal takes --text (its title), --short or --context") if
                    given.empty?
                @columns = given.to_h do |key|
                    column, = FIELDS.fetch(key)
                    [column, line.call(opts[key], "--#{key}")]
                end
            end

            def apply(change, db)
                row = db[:goals].where(ledger_id: change.ledger_id)
                                .order(:id).last
                fail!("no Goal block to edit") unless row
                title!
                change.update(:goals, row[:id], **@columns)
            end

            # What the write prints: each field changed, as the Goal block
            # shows it.
            def lines(snapshot)
                goal = snapshot.goals.last
                FIELDS.values.filter_map do |column, label|
                    "#{label}: #{goal[column]}" if @columns.key?(column)
                end
            end

            private

            def title!
                return unless @columns.key?(:title)

                @columns[:title] = Goal.flat(@columns[:title])
                problem = Text::Title.problem(@columns[:title])
                fail!(problem) if problem
            end

            def fail!(message) = raise(Refused, message)
        end
    end
end
