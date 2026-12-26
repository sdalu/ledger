# frozen_string_literal: true

require_relative "text"
require_relative "thread_state"

module LedgerViewer
    module Render
        # What the record's lists say of an item's state: the words of the
        # page's one vocabulary (ThreadState), a piece's why-line ("kept:
        # the user holds it") beside them, and the code of each noticed
        # line. Mixed into Record, whose entry and reading it uses.
        module RecordStates
            private

            # The fields of a piece's row that say its state: its word
            # and the tip on it, the why-line, and the row's colour (done
            # or dropped is drawn done).
            def state_fields(piece)
                state, why = ThreadState.of_piece(piece)
                { cls: %i[done dropped].include?(state) ? "is-done" : "",
                  state: state.to_s, extra: why_line(why),
                  tag_tip: "#{state}: #{ThreadState::MEANING.fetch(state)}" }
            end

            # Why a piece stands in its state, as the threads say it.
            def why_line(why)
                %(<span class="why-line">#{Text.escape(why)}</span>)
            end

            # The noticed lines: each with its code and the state word of
            # a thread, unopened, when the codes are known.
            def scope_rows
                return plain(@reading.scope_lines) if @noticed.empty?

                @noticed.map { |id, line| noticed_row(id, line) }
            end

            def noticed_row(id, line)
                said = "unopened: #{ThreadState::MEANING.fetch(:unopened)}"
                @entry.html(tag: id, state: "unopened", tag_tip: said,
                            text: undashed(line), anchor: "noticed-#{id}")
            end
        end
    end
end
