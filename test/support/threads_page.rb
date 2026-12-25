# frozen_string_literal: true

require_relative "sends"
require_relative "threads_fixture"

# What the tests of the threads page share: the fixture's ledger in the
# viewer's journal, the page of a signed-in session, the token its note
# is posted with and the outcome rows that note makes.
module ThreadsPageSupport
    include Sends

    DATA = %r{<script type="application/json" data-threads-data>(.*?)</script>}m

    def setup
        super
        @ledger = File.join(@dir, "threads", ".claude", "LEDGER.md")
        threads_fixture.build(@journal, @ledger)
        @lid = Digest::SHA1.hexdigest(@ledger)[0, 10]
    end

    # The fixture whose ledger the page is drawn from.
    def threads_fixture = ThreadsFixture

    # The threads page, signed in (once per test).
    def page
        @signed ||= sign_in
        https "/l/#{@lid}/threads"
        last_response.body
    end

    def document = JSON.parse(page[DATA, 1])

    # The token of the threads page, which its note is posted with.
    def page_token = page[/data-token="(\h+)"/, 1]

    # The note of a view or a card opened, as the page posts it.
    def note(pairs, token: page_token, headers: {})
        @signed ||= sign_in
        body = URI.encode_www_form([["token", token], *pairs])
        https("/l/#{@lid}/threads/seen", :post, body, form.merge(headers))
    end

    # [rule, ref, detail] of the `threads` outcome rows, oldest first.
    def outcomes
        @journal.db[:outcomes].where(kind: "threads").order(:id)
                .select_map(%i[rule ref detail])
    end

    def events = @journal.db[:events].count
end
