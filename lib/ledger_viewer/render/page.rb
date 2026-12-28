# frozen_string_literal: true

require_relative "age"

module LedgerViewer
    module Render
        # The page around a body, with the viewer script on and no
        # MathJax: the stylesheet and the script of public/ linked, by
        # the URL Assets gives them (the page's policy allows scripts and
        # styles from its own origin, and no inline script).
        class Page
            LOOK = { index: false, links: false, threads: false,
                     closed: false, styles: [].freeze,
                     scripts: [].freeze }.freeze

            def initialize(views, scope, assets)
                @views = views
                @scope = scope
                @assets = assets
            end

            # How a page looks beyond its body (LOOK): index,
            # the page is the index, whose rows the script swaps; links,
            # the page is a piece's links page, whose parts the script
            # swaps; threads, the page is a ledger's threads page, whose
            # data the script follows; closed, the page is a closed
            # ledger's or the list of them, read-only, which the script
            # never updates; styles, the names of more stylesheets of
            # public/, after the viewer's; scripts, the names of more
            # scripts of public/, after the viewer's.
            def html(title:, body:, stamp:, **look)
                unknown = look.keys - LOOK.keys
                raise ArgumentError, "unknown: #{unknown}" if unknown.any?

                render(title:, body:, stamp:, **LOOK, **look, live: true)
            end

            # A page that only says something (why a send was not
            # taken): no stamp, and the script left out.
            def notice(title:, body:)
                render(title:, body:, stamp: "", **LOOK, live: false)
            end

            private

            # The ages the body's helpers bracketed (Age) become elements
            # the script can find; the title holds no markup.
            def render(title:, body:, **locals)
                @views.render("shared/page", @scope,
                              locals.merge(title: Age.strip(title),
                                           body: Age.mark(body),
                                           **urls(locals)),
                              verbatim: true)
            end

            # The favicon's URL and the stylesheets' and scripts' (the
            # viewer's own first), in the order the page loads them.
            def urls(locals)
                { favicon: @assets.url("favicon.svg"),
                  sheets: urls_of("viewer.css", locals[:styles]),
                  scripts: urls_of("viewer.js", locals[:scripts]) }
            end

            def urls_of(first, more)
                [first, *more].map { @assets.url(it) }
            end
        end
    end
end
