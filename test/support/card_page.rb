# frozen_string_literal: true

# The Record tab, fetched once per test, and the pane of an item that a
# test reads.
module MemoPage
    def page
        @page ||= begin
            sign_in
            record_get
            last_response.body
        end
    end
end

module CardPage
    include MemoPage

    # The pane of the item an old card's ANCHOR named ("piece-P2", "q-O1",
    # "p-P1"), once per test.
    def card(anchor)
        id = anchor.split("-", 2).last
        (@panes ||= {})[id] ||= begin
            sign_in
            https "/l/#{@lid}/pane/#{id}"
            flunk("no pane for #{id}") unless last_response.ok?
            last_response.body
        end
    end
end
