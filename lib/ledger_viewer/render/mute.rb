# frozen_string_literal: true

module LedgerViewer
    module Render
        # The builders of a ledger page's forms (SayForm, WordForm,
        # PictureFold) on a page that writes nothing, a closed ledger's:
        # every one draws nothing, so no form or button that posts can
        # reach it by any part of the page.
        class Mute
            # The kit's say, word and picture, all drawing nothing.
            def self.builders
                mute = new
                { say: mute, word: mute, picture: mute }
            end

            def html(*) = ""
            def word(*) = ""
            def drop(*) = ""
            def ask(*) = ""
            def close(*) = ""
            def abandon(*) = ""
            def question(*) = ""
            def piece(*) = ""
        end
    end
end
