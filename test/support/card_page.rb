# frozen_string_literal: true

# The ledger's page, fetched once per test, and the card or row of it
# that a test reads.
module MemoPage
    def page
        @page ||= begin
            sign_in
            https "/l/#{@lid}/cards"
            last_response.body
        end
    end
end

module CardPage
    include MemoPage

    # The card or row whose id is ANCHOR, to its closing tag's start.
    def card(anchor)
        from = page.index(%(id="#{anchor}")) or flunk("no #{anchor}")
        page[from...page.index("</li>", from)]
    end
end

# The signed-in page's card of piece P1, to its closing tag.
module FirstPieceCard
    def card = page[%r{<li[^>]* id="p-P1".*?</li>}m]
end
