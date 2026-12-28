# frozen_string_literal: true

require "ledger/asked_since"
require "ledger/commands/word_carried"
require "ledger/commands/word_start"
require "ledger/series"
require "ledger/series_late"
require "ledger/threads_events"

module Ledger
    module Commands
        # `word PATH --series 'P7 P4 P5 P3' --word commit[,push]`: one word
        # naming a series of pieces that will await it later. It is filed
        # as rows of `series_words`, one per piece, and each is consumed
        # when its piece awaits commit under a green gate stamp
        # (SeriesConsume); a push word waits for the commits and is spent
        # by the push (Hooks::SeriesPush). Heard like any word: the user
        # wrote after the earliest named piece was asked, or `--take`
        # files the viewer's entries. Mixed into Word, with WordStart (one
        # include line keeps Word within its size limit).
        module WordSeries
            include WordStart
            include WordCarried

            PIECE = /\AP[1-9]\d*\z/
            OPTIONS = {
                series: ["--series PIECES",
                         "P<n>... that will await the word later: each is " \
                         "consumed when it awaits commit under a green " \
                         "gate stamp"],
                quote: ["--quote TEXT",
                        "with --series, the user's message (the series as " \
                        "filed by default)"]
            }.merge(WordCarried::OPTIONS).freeze

            # `word --series` takes no target: its run is this one, the
            # word's own for any other call.
            module Entry
                private

                def run(path, id = nil)
                    return super unless @opts.key?(:series)

                    series(path, id)
                end
            end

            def self.included(base) = base.prepend(WordCarried::Entry, Entry)

            private

            def series(path, id)
                refuse("--series names the pieces: no P<n> target with it") if
                    id
                words = Series.parse(need(:word))
                refs = series_refs(@opts[:series])
                ids = takes
                result = write(path) do |change|
                    file_series(change, refs, words, ids, path)
                end
                report_series(result, path, ids)
                0
            end

            def series_refs(text)
                refs = text.to_s.split(/[,\s]+/).reject(&:empty?)
                refuse("--series names no piece") if refs.empty?
                bad = refs.grep_v(PIECE)
                refuse("--series takes P<n> ids, not #{bad.first}") if bad.any?
                dup = refs.tally.find { |_, count| count > 1 }
                refuse("--series names #{dup.first} twice") if dup
                refs
            end

            # The write also gives the word to the pieces already awaiting
            # commit (SeriesLate, kept in @late for the report).
            def file_series(change, refs, words, ids, path)
                pieces = refs.map { find(change, it, path) }
                pieces.each { settled!(it) }
                heard!(since(pieces)) if ids.empty?
                take(change, ids)
                rows(change, pieces, words, series_quote(refs, words))
                @late = SeriesLate.new(change, journal.db).call(pieces)
                change.event_id
            end

            def rows(change, pieces, words, quote)
                pieces.each_with_index do |piece, position|
                    change.insert(:series_words, event_id: change.event_id,
                                                 position:, quote:,
                                                 piece_id: piece[:id],
                                                 words: words.join(","))
                end
            end

            # A piece that is dropped, replaced or already committed has
            # no word left to wait for.
            def settled!(piece)
                held = journal.db[:piece_commits].where(piece_id: piece[:id])
                return unless Series::GONE.include?(piece[:status]) ||
                              held.any?

                refuse("P#{piece[:n]} is done: a series names pieces that " \
                       "will still await the word")
            end

            def since(pieces)
                pieces.map { AskedSince.piece(journal.db, it[:id]) }.min
            end

            # The user's message as --quote gives it, else the series as
            # filed.
            def series_quote(refs, words)
                return carried_quote if @proof

                given = @opts[:quote]
                return line(given, "--quote").tap { quoted!(it) } if given

                list = refs.join(" ")
                commit = "commit #{list}" if words.include?("commit")
                push = commit ? "push" : "push after #{list}" if
                    words.include?("push")
                [commit, push].compact.join(", ")
            end

            def report_series(result, path, ids)
                lines = [Series.lines(result.after).last, *@late.said]
                lines << take_line(result.after, ids) if ids.any? &&
                                                         !result.dry
                emit(result, path, first: "series word filed", lines:)
                note_series(result)
                @late.record(result, journal.path, err: @err)
            end

            def note_series(result)
                return if result.dry

                group = Series.groups(result.after)
                              .find { it.event_id == result.value }
                ThreadsEvents.record(
                    mechanism: Series::MECHANISM, event: "series-filed",
                    detail: Series.detail(group), path: journal.path,
                    ledger_id: result.after.ledger_id, err: @err
                )
            end
        end
    end
end
