# frozen_string_literal: true

require "ledger/carried"
require "ledger/carried/check"
require "ledger/carried/own"
require "ledger/series"
require "ledger/text/awaits"
require "ledger/threads_events"

module Ledger
    module Commands
        # `word … --carried-by SESSION --message ID`: the word is one the
        # user typed to the session SESSION, which relayed it; it is read
        # from that session's transcript instead of from this one's, if
        # every condition of Carried::Check holds. It takes the place of
        # the hearing (Heard) of `word` and of `word --series`, files the
        # same decision or series, and records the carrier with it, then
        # a `words.carried` outcome per piece; a refusal is a
        # `words.carried-refused` outcome. Mixed into Word with WordSeries.
        module WordCarried
            OPTIONS = {
                carried_by: ["--carried-by SESSION",
                             "the session id of the session the user typed " \
                             "the word to, which relayed it (needs --message)"],
                message: ["--message ID",
                          "the id (`uuid`) of the user's message in the " \
                          "carrier's transcript (needs --carried-by)"]
            }.freeze
            TAKE = "--carried-by and --take are two sources of the word"
            QUOTE = "--quote is the user's message: --carried-by reads it"

            # Wraps the run of `word`: the carried flags checked before
            # anything is read, the outcomes written around it.
            module Entry
                private

                def run(path, id = nil)
                    return super unless @opts.key?(:carried_by) ||
                                        @opts.key?(:message)

                    carrying(path, id)
                    code = super
                    carried_outcome("carried", path, @carry[:refs],
                                    @proof&.note)
                    code
                rescue Carried::Refusal => e
                    refused_outcome(path, e)
                    raise
                end
            end

            private

            # What the command files: the pieces and the words.
            def carrying(path, id)
                %i[carried_by message].each { flag!(it) }
                alone!
                @carry_path = path
                refs = @opts.key?(:series) ? series_refs(@opts[:series]) : [id]
                @carry = { refs: refs.compact, words: carried_words }
            end

            # The carrier is the only source of the word.
            def alone!
                refuse(TAKE) if takes.any?
                refuse(QUOTE) if @opts.key?(:quote)
            end

            def carried_words
                return Series.parse(need(:word)) if @opts.key?(:series)

                Text::Awaits.split(need(:word).strip).map(&:strip)
                            .reject(&:empty?)
            end

            def flag!(name)
                return if @opts.key?(name)

                refuse("--#{name.to_s.tr("_", "-")} is required")
            end

            # Replaces the hearing: the user wrote the word to the carrier.
            def heard!(since)
                return super unless @carry

                row = journal.ledger(@carry_path)
                input = Carried::Own.input(transcript, journal.db,
                                           row[:id], ENV)
                @proof = Carried::Check.new(
                    input, target(row, since),
                    session: @opts[:carried_by].to_s.strip,
                    message: @opts[:message].to_s.strip
                ).call
            end

            def target(row, since)
                names = ["ledger", File.basename(row[:place])].uniq
                Carried::Target.new(refs: @carry[:refs], words: @carry[:words],
                                    names:, ledger_id: row[:id], since:)
            end

            # What `word` files with the decision: the carrier, else the
            # viewer's entries taken.
            def source(ids)
                return " (#{@proof.note})" if @proof

                " (#{ids.join(", ")}, from the viewer)" if ids.any?
            end

            # The series' quote: the user's message, one line, and the
            # carrier.
            def carried_quote
                "#{@proof.text.gsub(/\s+/, " ").strip}; #{@proof.note}"
            end

            # One `words.EVENT` outcome per ref (one without ref when
            # REFS is empty), unless the command only previews.
            def carried_outcome(event, path, refs, detail)
                return if @opts[:dry_run]

                id = journal.ledger(path)[:id]
                (refs.empty? ? [nil] : refs).each do |ref|
                    ThreadsEvents.record(mechanism: Series::MECHANISM, event:,
                                         ref:, detail:, path: journal.path,
                                         ledger_id: id, err: @err)
                end
            end

            def refused_outcome(path, refusal)
                refs = @carry[:refs]
                carried_outcome("carried-refused", path,
                                refs.one? ? refs : [],
                                "#{refusal.message}; carrier " \
                                "#{@opts[:carried_by]}, message " \
                                "#{@opts[:message]}")
            end
        end
    end
end
