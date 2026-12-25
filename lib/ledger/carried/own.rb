# frozen_string_literal: true

require "json"
require "time"

require "ledger/carried"
require "ledger/carried/check"
require "ledger/carried/lines"

module Ledger
    module Carried
        # What this session holds for a carried word: what the user said
        # here (the transcript's messages and the viewer's entries of the
        # ledger), and the transcript's records, which hold the peer
        # messages.
        module Own
            module_function

            # The Check::Input of TRANSCRIPT (nil: none found), the
            # journal DB and the ledger LEDGER_ID; ENV names the
            # transcripts' directory.
            def input(transcript, db, ledger_id, env)
                unless transcript
                    Carried.refuse(:grant, "no transcript of this session " \
                                           "found")
                end
                said = transcript.messages + viewer(db, ledger_id)
                Check::Input.new(db:, env:, messages: said,
                                 records: Lines.read(transcript.path))
            rescue SystemCallError, EncodingError
                Carried.refuse(:unreadable, "this session's transcript " \
                                            "cannot be read")
            end

            # [[ms, text]] of the viewer's entries of the ledger.
            def viewer(db, ledger_id)
                rows = db[:inbox_entries].where(ledger_id:, malformed: false)
                rows.filter_map do |row|
                    text = JSON.parse(row[:payload])["text"]
                    [(Time.parse(row[:at]).to_r * 1000).to_i, text] if text
                rescue JSON::ParserError, ArgumentError, TypeError
                    nil
                end
            end
        end
    end
end
