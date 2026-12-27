# frozen_string_literal: true

require_relative "reading"
require_relative "terms"
require_relative "text"

module LedgerViewer
    module Render
        # The state of a piece as a thread, derived from its own status and
        # the words it waits for, and the next step it names: the
        # vocabulary of the threads page's states. Never stored.
        module ThreadState
            # Why a live piece is live, in words.
            LIVE_WHY = { "out" => "out with a session",
                         "back" => "sent back to the plan" }.freeze

            # An ask's state as a thread's, with the words that say it:
            # asked and not answered is the session's turn, so live; only
            # an answer filed and not read is owed by the user, so waiting.
            ASK_STATES = { "asked" => [:live, "the session's turn"],
                           "answered" => [:waiting, "answer unread"],
                           "read" => [:done, "read"],
                           "acted-on" => [:done, "acted on"] }.freeze

            # What each state says, as the legend of the page says it: the
            # one vocabulary of the rows, the pane, the board, the map and
            # the record.
            MEANING = {
                unopened: "planned or noticed, not started",
                live: "in progress, by a session or sent back; an ask " \
                      "asked and not answered is the session's turn",
                waiting: "waits on you: a word to give, a question to " \
                         "answer, an answer to read; an ask waits only as " \
                         "an answer unread",
                parked: "set aside until its trigger fires; a fired " \
                        "trigger waits to be picked up",
                done: "verified, answered, read, or kept with evidence",
                dropped: "replaced or abandoned"
            }.freeze

            # What kept is, said once for every surface.
            KEPT = "kept is a reason, not a state: a kept piece with " \
                   "evidence is done and says \"kept: REASON\"; without " \
                   "evidence it is live and flagged"

            # The flag a kept piece without evidence carries.
            UNPROVEN = { rule: "kept-no-evidence",
                         text: "kept without evidence: live until it has " \
                               "some" }.freeze

            module_function

            # [state, why] of `piece` (a piece of the ledger's document):
            # dropped (dropped, obsolete), parked (deferred), waiting
            # (a word awaited, or blocked), then by status: done
            # (verified), unopened (planned), live (out, back); a kept
            # piece is done with evidence, else live.
            def of_piece(piece)
                status = piece["status"]
                words = Reading.words(piece)
                return [:dropped, status] if Standing::GONE.include?(status)
                return [:parked, "deferred until #{piece["until"]}"] if
                    status == "deferred"
                return [:waiting, "waits for #{asked(words)}"] if words.any?
                return [:waiting, "blocked"] if status == "blocked"

                settled(piece, status)
            end

            # [state, why] of an ask of the document: live while it is
            # asked and not answered (the session's turn), waiting once
            # answered and not read (the user's), done once read or acted
            # on, dropped when another replaced it.
            def of_ask(ask)
                return [:dropped, "superseded by #{ask["superseded_by"]}"] if
                    ask["state"] == "superseded"

                ASK_STATES.fetch(ask["state"])
            end

            # Why a live noticed line stands: not started, or kept by the
            # user for the reason `kept`.
            def of_noticed(kept)
                kept ? "kept by you: #{kept}" : "noticed, not started"
            end

            # What a piece does next: its doing line, else its plan; nil
            # when it has neither.
            def step(piece)
                [piece["doing"], piece["plan"]].find { !blank?(it) }
            end

            # What the awaited words ask of the user, said plainly: `other`
            # by its own text, any other word by its name.
            def asked(words)
                words.map do |word, what|
                    next "your #{word}" unless word == "other"

                    what.empty? ? "your word" : "your word: #{what}"
                end.join("; ")
            end

            def settled(piece, status)
                case status
                when "verified" then [:done, "verified"]
                when "kept" then kept(piece)
                when "planned" then [:unopened, "planned, not started"]
                else [:live, LIVE_WHY.fetch(status)]
                end
            end

            def kept(piece)
                why = "kept: #{piece["kept_reason"]}"
                [unproven?(piece) ? :live : :done, why]
            end

            # Whether `piece` is kept and holds no evidence.
            def unproven?(piece)
                piece["status"] == "kept" && blank?(piece["evidence"])
            end

            def blank?(text) = Text.strip(text).empty?
        end
    end
end
