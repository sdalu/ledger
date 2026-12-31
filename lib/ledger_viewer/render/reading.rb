# frozen_string_literal: true

require "json"
require "time"

require_relative "building"
require_relative "granting"
require_relative "helpers"
require_relative "standing"
require_relative "terms"
require_relative "text"
require_relative "waiting_order"

module LedgerViewer
    module Render
        # A ledger as its JSON v1 document gives it (Ledger::Read, string
        # keys), with the derived views the pages compute from it: the
        # answers and words sent and not filed, what is owed, when a word
        # was first awaited, the index's state cell and counts. What the
        # index shows of a ledger is here.
        class Reading
            IN_FLIGHT = %w[blocked back out planned deferred].freeze
            MET = %w[x -].freeze
            # How many criteria, pieces and kept pieces a ledger counts.
            Counts = Data.define(:crit_met, :crit, :verified, :pieces, :kept)

            include Building
            include Granting
            include Standing
            include WaitingOrder

            def initialize(data) = @data = data

            # The open questions, those being prepared among them.
            def questions = @data.fetch("questions")

            def pieces = @data.fetch("pieces")

            # What the piece or question ID carries to look at: the export's
            # counts by kind, those above zero; {} for an id that carries none
            # or is neither.
            def attachments_of(id)
                item = [*pieces, *questions, *closed_questions]
                       .find { it["id"] == id }
                item ? Reading.attachments(item) : {}
            end

            # What the piece or question row ITEM carries to look at: the
            # export's counts by kind, those above zero.
            def self.attachments(item)
                item.fetch("attachments").select { |_, count| count.positive? }
            end

            # The live noticed lines, `{id, parent, line}` and `kept_why`
            # for one the user kept.
            def noticed_items = @data.fetch("noticed_items", [])

            # The status line proposes the close, the Close offered.
            def ready_to_close? = status.end_with?("done: propose close")

            # {"O3" => ISO time, "P4:commit" => ISO time}.
            def asked = @data.fetch("asked")

            def criteria = @data.fetch("criteria")

            # The decisions and the links, as their objects.
            def decision_rows = @data.fetch("decisions")
            def links = @data.fetch("links")

            # The decision that answers the question ID, its row: the
            # latest `answers` edge to it; nil while none is filed.
            def answer_of(id)
                edge = links.reverse_each.find do |link|
                    link["kind"] == "answers" && link["to"] == id
                end
                edge && decision_rows.find { it["id"] == edge["from"] }
            end

            # When the ledger last changed: its last event.
            def updated = Time.iso8601(@data.fetch("ledger")["updated_at"])

            # When the ledger stands stale since: its last write, while a
            # session linked to it worked on past it (Ledger::Freshness);
            # nil when it is not stale, else an ISO 8601 time.
            def stale_since = @data.fetch("ledger")["stale_since"]

            # A piece's words as [[word, what 'other' needs or ""]].
            def self.words(piece)
                piece["awaits"].map { [it["word"], it["what"].to_s] }
            end

            # A question's options as their lines, `A = what; cost`.
            def self.options(question)
                question["choices"].map { it["text"] }
            end

            # A criterion's text with its evidence or why, as its line
            # says it after the id.
            def self.criterion(criterion)
                criterion["line"].sub(/\A- \[.\] D\d+: /, "")
            end

            # A piece's title and detail as one line, `Title: detail`.
            def self.what(piece)
                detail = piece["detail"].to_s
                detail.empty? ? piece["title"] : "#{piece["title"]}: #{detail}"
            end

            # {O<n> => the latest answer sent and no session took}; a
            # comment on a question, or a picture asked, is no answer.
            def sent_answers
                @sent_answers ||= unfiled.each_with_object({}) do |entry, out|
                    ref = entry["ref"]
                    out[ref] = entry if ref.to_s.match?(/\AO\d+\z/) &&
                                        !Terms.aside?(entry)
                end
            end

            # {P<n> => the latest word sent on that piece, not filed}.
            def sent_words
                @sent_words ||= unfiled.select { sent_word?(it) }
                                       .to_h { [it["ref"], it] }
            end

            # When a piece's longest-awaited word was first seen, or "".
            def word_since(piece)
                keys = piece["awaits"].map { "#{piece["id"]}:#{it["word"]}" }
                keys.filter_map { asked[it] }.min_by { Time.iso8601(it) } || ""
            end

            def counts
                live = pieces.reject { GONE.include?(it["status"]) }
                kept = live.count { it["status"] == "kept" }
                Counts.new(kept:, pieces: live.length - kept, **criteria_count,
                           verified: status_count("verified"))
            end

            private

            def unfiled = inbox.reject { it["taken"] }

            def filled?(value) = Helpers.filled?(value)

            def sent_word?(entry)
                filled?(entry["word"]) && filled?(entry["ref"])
            end

            def status_count(status) = pieces.count { it["status"] == status }

            def criteria_count
                { crit: criteria.length,
                  crit_met: criteria.count { MET.include?(it["mark"]) } }
            end
        end
    end
end
