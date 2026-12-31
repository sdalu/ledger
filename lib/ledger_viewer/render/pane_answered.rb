# frozen_string_literal: true

require_relative "answered"
require_relative "pane_draw"
require_relative "text"

module LedgerViewer
    module Render
        # What the pane of an answered question draws, read only: the
        # option the filed decision chose, marked, the options it did not,
        # who answered and when, and the user's own words. The choice is
        # read from the decision's quoted option (`O2: "A = h" — why`),
        # matched to one option's label exactly; a decision that names no
        # option, or names two, marks none and the pane says so. A
        # question answered per item reads each item's pick the same way,
        # from `ITEM = LABEL` or `ITEM: LABEL` in the decision.
        class PaneAnswered
            include PaneDraw

            WHO = { "user" => "the user", "me" => "the session" }.freeze
            DASH = /\A\s*—\s*/

            # `ids` as PaneForms takes them (lid, token, node).
            def initialize(views, scope, reading, ids)
                @views = views
                @scope = scope
                @reading = reading
                @ids = ids
                @node = ids.fetch(:node)
                @mockups = ids.fetch(:mockups)
            end

            # The block for `question`, a row of closed_questions; "" when
            # the question is not answered.
            def html(question)
                return "" unless question["closed_at"]

                draw("pane_answered", **locals(question))
            end

            private

            # The partial's locals: {groups, chosen, decision, words, says,
            # who, at}: `groups` each {item, options}, an option {label,
            # effect, cost, shot, recommended, chosen}; `chosen` whether any
            # option is marked; `words` the user's own words after the
            # choice; `says` the decision's whole text, when the marks do
            # not carry it.
            def locals(question)
                row = @reading.answer_of(question["id"]) || {}
                text = decision_text(question, row)
                said, words = split(text)
                groups = groups(question, said, text)
                { groups:, chosen: groups.any? { marked?(it) }, words:,
                  decision: row["id"], says: says(question, groups, text),
                  who: WHO.fetch(row["by"], row["by"]),
                  at: at(question, row) }
            end

            # The decision's words after its `O<n>:`.
            def decision_text(question, row)
                row.fetch("body", "").delete_prefix("#{question["id"]}:")
                   .strip
            end

            # The decision's text, unless the mark on the one option it
            # chose already says all of it.
            def says(question, groups, text)
                carried = groups.any? { marked?(it) }
                carried && question["items"].empty? ? "" : text
            end

            # [the option the decision quotes, the words that follow it].
            def split(text)
                quote = Answered::QUOTED.match(text)
                return unquoted(text) unless quote

                [quote[1].gsub('\\"', '"'), quote.post_match.sub(DASH, "")]
            end

            def unquoted(text)
                said, rest = text.split(" — ", 2)
                [said.to_s, rest.to_s]
            end

            def at(question, row)
                time = Text.minute(question["closed_at"])
                time.empty? ? row["date"].to_s : time
            end

            def marked?(group) = group[:options].any? { it[:chosen] }

            def groups(question, said, body)
                items = question["items"]
                if items.empty?
                    [{ item: nil, options: pick(options(question, nil), said) }]
                else
                    items.map do |item|
                        picked = item_pick(item, body)
                        { item:, options: pick(options(question, item),
                                               picked) }
                    end
                end
            end

            # The question's options; `item` is the one a recommendation
            # (`S1 A, S2 B`) names the option of, nil for a question
            # answered as a whole.
            def options(question, item)
                shots = @mockups.shots(question)
                question["choices"].map do |choice|
                    label = choice["label"]
                    { label:, effect: choice["effect"].to_s,
                      cost: choice["cost"].to_s, chosen: false,
                      shot: shots.fetch(choice["text"], ""),
                      recommended: leads?(question["recommend"].to_s, label,
                                          item) }
                end
            end

            # `options` with the one `said` names marked and first; as
            # they came when it names none or more than one.
            def pick(options, said)
                hit = options.select { names?(said, it[:label]) }
                return options unless hit.length == 1

                [hit.first.merge(chosen: true), *options - hit]
            end

            # Whether the recommendation gives `label` (for `item`, when
            # it names one): it begins with the whole label, or has the
            # item then the label after a comma.
            def leads?(recommended, label, item)
                lead = item ? "(?:\\A|,\\s*)#{Regexp.escape(item)}\\s+" : "\\A"
                whole = "(?![[:alnum:]])"
                recommended.match?(/#{lead}#{Regexp.escape(label)}#{whole}/)
            end

            def names?(said, label)
                said == label || said.start_with?("#{label} = ", "#{label}: ")
            end

            # What the decision's words say ITEM took: the text after
            # `ITEM = ` or `ITEM: `, up to the next separator.
            def item_pick(item, body)
                found = /(?:\A|[\s;,|"(])#{Regexp.escape(item)}\s*[:=]
                         \s*([^;,|")]+)/x.match(body)
                found ? found[1].strip : ""
            end
        end
    end
end
