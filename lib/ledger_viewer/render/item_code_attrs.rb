# frozen_string_literal: true

require_relative "text"

module LedgerViewer
    module Render
        # The attributes an item's code carries, whether it is a link or an
        # inert span: what public/item_code.js reads to draw the one tip
        # (code and title, state, reason, next step, last touched, and for
        # a piece its risk and the first line of its plan). Both renderers,
        # this one and the script's, write the same names.
        module ItemCodeAttrs
            module_function

            # The attributes of ID drawn from `look` (an ItemCode::Look),
            # as one string: the data attributes, and for a link (`named`)
            # its accessible name after the code.
            def data(id, look, named: false)
                list = [%(data-code="#{id}")]
                list << label(id, look) if named
                list << %(data-state="#{look.state}") if
                    ItemCode::STATES.include?(look.state.to_s)
                list.concat(said(look))
                list << %(data-lid="#{look.lid}") if look.lid
                list.join(" ")
            end

            # The accessible name of a link to ID.
            def label(id, look)
                title = look.title.to_s
                said = title.empty? ? id : "#{id}, #{title}"
                %(aria-label="#{Text.escape(said)}")
            end

            # The attributes that carry words, none when blank.
            def said(look)
                { title: look.title, reason: look.reason,
                  next: look.next_step, touched: look.touched,
                  risk: look.risk, plan: look.plan }.filter_map do |name, text|
                    text = text.to_s
                    %(data-#{name}="#{Text.escape(text)}") unless text.empty?
                end
            end
        end
    end
end
