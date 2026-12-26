# frozen_string_literal: true

module Ledger
    module Commands
        # `criterion PATH D<n> (--met E | --unmet W | --unmark | --text T)`
        # `criterion PATH D<n> --goal G<n>` and `criterion PATH new --text T
        # [--goal G<n>]`: mark a criterion met or not met, take its mark
        # back, reword it, tie it to another goal of the ledger, or add
        # one, tied to the latest goal not done unless --goal names another.
        class Criterion < CLI::Command
            USAGE = "PATH ID"
            SYNOPSIS = "PATH new|D<n> --text T|--met E|--unmet W|--unmark|" \
                       "--goal G<n>"
            SUMMARY = "add a Done when criterion, reword one, mark it met " \
                      "or not met, or unmark it"
            OPTIONS = {
                met: ["--met EVIDENCE", "mark it met, with the evidence"],
                unmet: ["--unmet WHY", "mark it not met, with why"],
                text: ["--text TEXT", "its words; new needs them"],
                goal: ["--goal G<n>", "its goal; new takes the latest goal " \
                                      "not done by default"]
            }.freeze
            ID = /\AD[1-9]\d*\z/
            GOAL = /\AG([1-9]\d*)\z/
            EMPTY = "--met takes the evidence, --unmet the reason, --text " \
                    "the words; none may be empty"
            ONE = "give one of --met, --unmet, --unmark, --text, --goal"

            private

            def flags(parser)
                parser.on("--unmark", "back to [ ], its evidence or why " \
                                      "cleared") { @opts[:unmark] = true }
                dry_run(parser)
            end

            def run(path, id)
                return add(path) if id == "new"

                unless ID.match?(id)
                    refuse("the target is D<n>, or `new` with --text")
                end
                result = write(path, own: id) { |change| mark(change, id) }
                emit(result, path,
                     lines: [Render::Markdown.line(result.after, id)])
                0
            end

            def add(path)
                refuse("new takes --text, and --goal") if
                    @opts[:met] || @opts[:unmet] || @opts[:unmark]
                text = line(@opts[:text], "--text")
                goal = goal_id(journal.db, journal.ledger(path)[:id])
                add_item(path, "D", :criteria, mark: " ", text:, goal_id: goal)
            end

            # The row id of the goal --goal names, else of the latest goal
            # not done (nil when every goal is done).
            def goal_id(db, ledger_id)
                goals = db[:goals].where(ledger_id:)
                word = @opts[:goal] or
                    return goals.where(done_at: nil).reverse(:n).get(:id)

                number = GOAL.match(word) or
                    refuse("--goal takes G<n>, a goal of the ledger")
                goals.where(n: number[1].to_i).get(:id) or
                    refuse("#{word} is no goal of the ledger")
            end

            def mark(change, id)
                row = find(change, id)
                change.update(:criteria, row[:id], **columns(change, row))
            end

            def find(change, id)
                change.resolve(id).last
            rescue Unknown
                refuse("#{id} is not a criterion under Done when")
            end

            # The columns a D<n> command sets: a new text, a goal, a mark, or
            # none.
            def columns(change, row)
                one_of
                return { text: line(@opts[:text], "--text") } if @opts[:text]
                return { goal_id: goal_id(change.db, change.ledger_id) } if
                    @opts[:goal]
                return unmarked(row) if @opts[:unmark]

                marked(@opts[:met], @opts[:unmet])
            end

            def one_of
                met, unmet, text, unmark, goal = @opts.values_at(
                    :met, :unmet, :text, :unmark, :goal
                )
                refuse("--text goes alone, without --met or --unmet") if
                    text && (met || unmet)
                refuse(ONE) unless [met, unmet, text, unmark, goal].one?
            end

            def marked(met, unmet)
                value = (met || unmet).to_s.strip
                refuse(EMPTY) if value.empty?
                return { mark: "x", evidence: value, why: nil } if met

                { mark: "-", why: value, evidence: nil }
            end

            def unmarked(row)
                if row[:mark] == " "
                    refuse("D#{row[:n]} is not marked: nothing to unmark")
                end
                { mark: " ", evidence: nil, why: nil }
            end
        end
    end
end
