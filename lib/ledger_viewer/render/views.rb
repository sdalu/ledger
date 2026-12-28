# frozen_string_literal: true

require "tilt"
require "erubi"

require_relative "attachments"
require_relative "helpers"
require_relative "icons"
require_relative "item_code"
require_relative "markup"
require_relative "reading"
require_relative "terms"
require_relative "text"
require_relative "tips"

module LedgerViewer
    module Render
        # The ERB files of views/, rendered outside Sinatra: <%= %> is
        # escaped the way html.escape does it (a quote is
        # &#x27;, a slash is left), <%== %> is for markup a helper built.
        # A fragment's source has its line breaks, and the indentation
        # after them, removed before it is compiled, because a page's
        # body is one line; a template that must keep its
        # newlines is rendered with `verbatim: true`.
        class Views
            OPTIONS = { escape: true, freeze_template_literals: false,
                        escapefunc: "::LedgerViewer::Render::Text.escape" }
                      .freeze
            BREAK = /\n[ \t]*/

            def initialize(dir)
                @dir = dir
                @cache = {}
                @lock = Mutex.new
            end

            def render(name, scope, locals = {}, verbatim: false)
                template(name, verbatim).render(scope, locals)
            end

            private

            def template(name, verbatim)
                @lock.synchronize do
                    @cache[[name, verbatim]] ||= compile(name, verbatim)
                end
            end

            def compile(name, verbatim)
                file = File.join(@dir, "#{name}.erb")
                source = File.read(file, encoding: "UTF-8")
                source = source.gsub(BREAK, "").chomp unless verbatim
                Tilt::ErubiTemplate.new(file, **OPTIONS) { source }
            end
        end

        # What a template calls: its partials and the helpers that build
        # markup from a ledger's text.
        class Scope
            # tips and titles: a ledger page's tooltips, and the titles of
            # its items, which an id link carries as a tip; facts: what
            # each item's code says (CodeFacts), its state among it, which
            # colours the code; inert: whether the page has no pane, so
            # that a code is no link.
            def initialize(views, tips: nil, titles: {}, facts: {},
                           inert: false)
                @views = views
                @tips = tips
                @titles = titles
                @facts = facts
                @inert = inert
            end

            # A scope of its own for one page: its own tips, its titles and
            # the facts of its items (those of this scope when not given).
            def page(titles = @titles, facts: @facts, inert: @inert)
                Scope.new(@views, tips: Tips.new, titles:, facts:, inert:)
            end

            def tip(text, hidden: false) = @tips.tip(text, hidden:)

            # A partial with its locals, as a Hash, as keywords, or both.
            def partial(name, locals = {}, **more)
                @views.render(name, self, locals.merge(more))
            end

            def chip(text, attrs = "") = Helpers.chip(text, attrs)

            # The code of item ID as ItemCode draws it, what it says the
            # page's (its facts, else its title); `inert` for one inside a
            # link of its own.
            def code(id, inert: @inert, **more)
                said = { title: @titles[id], **@facts.fetch(id, {}) }
                ItemCode.html(id, inert:, **said, **more)
            end

            # The code of the item ID of a Node of the index, inert: it is
            # drawn inside a link to the item.
            def node_code(node, id, **more)
                code(id, inert: true, **node.facts.fetch(id, {}), **more)
            end

            # The code of ID when the page knows the item, else nil.
            def known_code(id)
                code(id) if @facts.key?(id) || @titles.key?(id)
            end

            # What turns an id of a text into a code: none on a page that
            # has no pane, whose text keeps its links to its own rows.
            def linker = @inert ? nil : method(:known_code)

            def icon(name) = Icons.icon(name)

            def bar(done, total) = Helpers.bar(done, total)

            # A piece's awaited words as icons; the words themselves
            # follow them, for a screen reader only unless `visible`.
            def words_span(piece, visible: false)
                words = Reading.words(piece)
                icons = words.map { icon(Terms::WORD_ICON.fetch(it.first)) }
                cls = visible ? "word" : "visually-hidden"
                %(<span class="words">#{icons.uniq.join}<span class="#{cls}">) +
                    "#{Text.escape(Terms.awaits_label(words))}</span></span>"
            end

            def inline(text)
                Markup.inline(text, @tips && [@tips, @titles, linker])
            end

            def legend_ids = Helpers::LEGEND_IDS

            def legend_colours = Helpers::LEGEND_COLOURS

            def legend_meters = Helpers::LEGEND_METERS

            def attachment_legend = Attachments.legend
        end
    end
end
