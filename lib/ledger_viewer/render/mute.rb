# frozen_string_literal: true

module LedgerViewer
    module Render
        # The builders of a ledger page's forms (SayForm, WordForm)
        # on a page that writes nothing, a closed ledger's:
        # every one draws nothing, so no form or button that posts can
        # reach it by any part of the page.
        class Mute
            # The kit's say and word, both drawing nothing.
            def self.builders
                mute = new
                { say: mute, word: mute }
            end

            def html(*) = ""
            def close(*) = ""
            def abandon(*) = ""
        end
    end
end
