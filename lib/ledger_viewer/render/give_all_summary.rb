# frozen_string_literal: true

require "json"

require_relative "helpers"

module LedgerViewer
    module Render
        # What the form that gives one set of words to several pieces
        # states before it sends: how many pieces and words, the highest
        # step risk and the highest work risk among the pieces (the
        # numbers and bands their word cards show), and the pieces whose
        # step cannot be taken back. `rows` is the same facts per piece,
        # as JSON, for the script that fits the line to the pieces shown.
        module GiveAllSummary
            module_function

            def of(pieces, names)
                rows = pieces.map { row(it) }
                step = top(rows, "step")
                work = top(rows, "work")
                { count: pieces.length, words: pieces.length * names.length,
                  step:, step_band: step && Helpers.risk_band(step),
                  work:, work_band: work && Helpers.risk_band(work),
                  irreversible: rows.select { it["irreversible"] }
                                    .map { it["id"] },
                  rows: JSON.generate(rows) }
            end

            def row(piece)
                { "id" => piece["id"], "step" => piece["step_risk"],
                  "work" => piece["work_risk"],
                  "irreversible" => piece["irreversible"] == true }
            end

            def top(rows, key) = rows.filter_map { it[key] }.max
        end
    end
end
