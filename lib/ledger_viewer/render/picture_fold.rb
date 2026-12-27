# frozen_string_literal: true

require_relative "clock"

module LedgerViewer
    module Render
        # What the request for a picture offers and says (PanePictureAsk):
        # the kinds a session can be asked for, and the line that says one
        # was asked and not filed.
        module PictureFold
            # The kinds offered, the session's pick first, as the user
            # reads them.
            KINDS = { "any" => "any: the session picks the cheapest that " \
                               "settles it",
                      "text" => "text: a text figure",
                      "svg" => "svg",
                      "screenshot" => "screenshot",
                      "page" => "page: a working web page" }.freeze

            module_function

            # The line that says a picture was asked and not filed.
            def line(entry)
                at = Clock.clock((entry["at"] || "").to_s)
                sent = at.empty? ? "" : ", sent #{at}"
                "picture asked: #{entry["id"]}#{sent} · " \
                    "not read by the session yet"
            end
        end
    end
end
