# frozen_string_literal: true

module Ledger
    # The user's series words (docs/journal.md, section 1): one word,
    # `commit`, `push` or both, naming pieces that will await it later.
    # The rows of `series_words` of one series share the event that filed
    # it. A piece's row is consumed when the piece awaits commit under a
    # green gate stamp (SeriesConsume); the push word waits until every
    # live piece of the series holds a commit and is spent by the push the
    # word-gate hook lets through, which records a `words.series-consumed`
    # outcome (Hooks::SeriesPush).
    #
    #     Series.parse("commit, push")            # => ["commit", "push"]
    #     Series.lines(snapshot, spent: spent)    # what show prints
    module Series
        WORDS = %w[commit push].freeze
        # The pieces that will never hold a commit.
        GONE = %w[dropped obsolete].freeze
        MECHANISM = "words"
        Group = Data.define(:event_id, :words, :quote, :rows)

        module_function

        # TEXT's words, each once, in the order WORDS lists them; Refused
        # when it names none or a word a series cannot carry.
        def parse(text)
            given = text.to_s.split(/[,\s]+/).reject(&:empty?)
            raise Refused, "--word is empty" if given.empty?

            bad = given - WORDS
            return WORDS & given if bad.empty?

            raise Refused, "a series carries commit and push, not " \
                           "#{bad.join(", ")}"
        end

        # The series of SNAPSHOT a close has not dropped, oldest first.
        def groups(snapshot)
            live = snapshot.series_words.reject { it[:dropped_at] }
            live.group_by { it[:event_id] }.map do |event, rows|
                rows = rows.sort_by { it[:position] }
                Group.new(event_id: event, words: rows.first[:words].split(","),
                          quote: rows.first[:quote], rows:)
            end
        end

        # The event ids of the series whose push word was spent, read
        # from the `words.series-consumed` outcomes of the ledger.
        def spent(db, ledger_id)
            rule = "#{MECHANISM}.series-consumed"
            db[:outcomes].where(ledger_id:, kind: "threads", rule:)
                         .select_map(:detail).filter_map do |detail|
                detail[/\Aseries (\d+): push/, 1]&.to_i
            end
        end

        # What GROUP waits for, as text; nil when nothing: a piece to
        # await the commit word, a piece to commit, or the push.
        def waiting(snapshot, group, spent)
            if group.words.include?("commit")
                row = unconsumed(snapshot, group).first
                return ref(snapshot, row) if row
            end
            return unless group.words.include?("push") &&
                          !spent.include?(group.event_id)

            uncommitted(snapshot, group) || "the push"
        end

        # The rows of GROUP whose commit word is still to come, the
        # pieces that will never hold a commit left out.
        def unconsumed(snapshot, group)
            group.rows.select { it[:decision_id].nil? && live?(snapshot, it) }
        end

        # `the commit of P5` for the first live piece of GROUP holding
        # none; nil when each holds one.
        def uncommitted(snapshot, group)
            held = snapshot.piece_commits.to_set { it[:piece_id] }
            row = group.rows.find do |one|
                live?(snapshot, one) && !held.include?(one[:piece_id])
            end
            "the commit of #{ref(snapshot, row)}" if row
        end

        # Whether every live piece of GROUP holds a commit.
        def committed?(snapshot, group) = uncommitted(snapshot, group).nil?

        def live?(snapshot, row)
            !GONE.include?(piece(snapshot, row)[:status])
        end

        def piece(snapshot, row)
            snapshot.pieces.find { it[:id] == row[:piece_id] }
        end

        def ref(snapshot, row) = "P#{piece(snapshot, row)[:n]}"

        # `commit P4 P5 P3, push`: the pieces still to consume, then the
        # push word.
        def text(snapshot, group)
            left = unconsumed(snapshot, group).map { ref(snapshot, it) }
            commit = "commit #{left.join(" ")}" if
                group.words.include?("commit") && left.any?
            [commit, ("push" if group.words.include?("push"))].compact
                                                              .join(", ")
        end

        # `series word: commit P4 P5 P3, push — waiting for P4`.
        def line(snapshot, group, waiting)
            "series word: #{text(snapshot, group)} — waiting for #{waiting}"
        end

        # `series 12: commit,push; 3 pieces`, what the outcomes of a
        # series say.
        def detail(group)
            "series #{group.event_id}: #{group.words.join(",")}; " \
                "#{group.rows.size} pieces"
        end

        # The line of each
        # series that waits; with PIECE (a row id), those naming it.
        def lines(snapshot, spent: [], piece: nil)
            groups(snapshot).filter_map do |group|
                next if piece && group.rows.none? { it[:piece_id] == piece }

                wait = waiting(snapshot, group, spent) or next
                line(snapshot, group, wait)
            end
        end

        # What a close drops: the series still waiting, as their lines,
        # and every series marked dropped, in the change CHANGE holds.
        def drop(change, snapshot, spent: [])
            lines = lines(snapshot, spent:)
            snapshot.series_words.reject { it[:dropped_at] }.each do |row|
                change.update(:series_words, row[:id], dropped_at: Write.now)
            end
            lines
        end
    end
end
