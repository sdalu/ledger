# frozen_string_literal: true

module LedgerViewer
    module Render
        # The decisions-by-me list of the RAID fold: the session's own
        # reviewable judgements, each with the facts and constraints it
        # rests on.
        class RaidJudgements
            def initialize(scope, reading)
                @scope = scope
                @reading = reading
            end

            def rows
                mine = @reading.decision_rows.select { it["by"] == "me" }
                mine.map { row(it) }
            end

            private

            def row(decision)
                text = @scope.inline(decision["body"])
                head = [%(<span class="tag status">by me</span>),
                        %(<span class="text">#{text}</span>)].join(" ")
                rests = rests_on(decision["id"])
                meta = rests.empty? ? "" : meta(rests)
                "<li>#{@scope.code(decision["id"])} #{head}#{meta}</li>"
            end

            def meta(rests)
                note = @scope.inline("rests on: #{rests.join(", ")}")
                %(<div class="meta">#{note}</div>)
            end

            def rests_on(id)
                links = @reading.links.select do |link|
                    link["kind"] == "rests_on" && link["from"] == id
                end
                links.map { it["to"] }
            end
        end
    end
end
