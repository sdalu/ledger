# frozen_string_literal: true

module LedgerViewer
    module Render
        # A text drawn from the current time alone (a wait age, "today"):
        # the page script compares a part with its next rendering without
        # it, and updates it in place. Its helpers return plain strings
        # that are escaped, split and quoted on their way into the page,
        # so the age is bracketed by two private-use characters that pass
        # through all of that untouched; the page's body then turns them
        # into <span data-age>, and drops them inside a tag, where an
        # element cannot go.
        module Age
            OPEN = "\u{E000}"
            CLOSE = "\u{E001}"
            # The two characters, as String#delete takes a set: some forty
            # times faster than a character-class gsub on a page's text.
            MARKS = "#{OPEN}#{CLOSE}".freeze
            TAG = /(<[^>]*>)/

            module_function

            # TEXT bracketed as an age; "" stays "", with nothing to mark.
            def of(text)
                text = text.to_s
                text.empty? ? text : "#{OPEN}#{text}#{CLOSE}"
            end

            # HTML with each bracketed age as <span data-age>; a bracket
            # inside a tag is dropped. Only the brackets are visited, by
            # byte offset: a page is megabytes and holds a few hundred.
            def mark(html)
                return html unless html.include?(OPEN) || html.include?(CLOSE)

                out = +""
                from = 0
                while (at = next_mark(html, from))
                    out << html.byteslice(from, at - from)
                    out << bracket(html, at)
                    from = at + OPEN.bytesize
                end
                out << html.byteslice(from..)
            end

            # The byte offset of the first bracket from FROM, or nil.
            def next_mark(html, from)
                [html.byteindex(OPEN, from),
                 html.byteindex(CLOSE, from)].compact.min
            end

            # What the bracket at AT becomes: nothing inside a tag (the
            # last `<` before it is not closed and a `>` follows), else the
            # element's tag.
            def bracket(html, at)
                opened = html.byterindex("<", at)
                closed = html.byterindex(">", at)
                return "" if opened && (closed.nil? || closed < opened) &&
                             html.byteindex(">", at)

                opening = html.byteslice(at, OPEN.bytesize) == OPEN
                opening ? "<span data-age>" : "</span>"
            end

            # TEXT without the brackets, for a place that holds no markup.
            def strip(text) = text.to_s.delete(MARKS)
        end
    end
end
