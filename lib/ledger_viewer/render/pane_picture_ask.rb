# frozen_string_literal: true

require_relative "pane_draw"
require_relative "picture_fold"

module LedgerViewer
    module Render
        # The request for a picture in the Pictures fold of a piece's or a
        # question's pane: the kinds offered and what it should show, sent
        # to /say as the picture ask of an item that has none, and a line
        # per picture asked and not filed. No form while one is waiting,
        # none once a picture is placed.
        class PanePictureAsk
            include PaneDraw

            KINDS = %i[piece question].freeze

            # `ids`: lid, token, node, done.
            def initialize(views, scope, reading, ids)
                @views = views
                @scope = scope
                @reading = reading
                @ids = ids
                @node = ids.fetch(:node)
            end

            # The fold's request for an item holding `pictures`: the form,
            # the lines of what is asked, or "".
            def html(pictures)
                return "" unless KINDS.include?(@node.kind)

                asked = @reading.unfiled_on(@node.id).select { it["picture"] }
                return "" if asked.empty? && (!pictures.empty? || @ids[:done])

                draw("pane_picture", lines: asked.map { PictureFold.line(it) },
                                     open: asked.empty?,
                                     kinds: PictureFold::KINDS)
            end
        end
    end
end
