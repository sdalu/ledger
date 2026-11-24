# frozen_string_literal: true

require_relative "ledger_fixture"

# The journal of the tests of the closed pages: alpha live (the viewer
# test's own), gamma abandoned (a decision, a piece and a picture in its
# history, its question open when it closed), and `finish_delta` for
# delta, finished and closed after it.
module ClosedLedgers
    include LedgerFixture

    ROUTE = ["--route", "sonnet, effort: low"].freeze

    # What a page that writes nothing must not hold: a form or a field,
    # or the class of any control that posts (send, word, answer,
    # comment, drop, abandon, close, waker and batch switches, tray, the
    # note, the inbox).
    WRITES = ["<form", "<textarea", "<input", "<select", 'type="submit"',
              'class="say', "give-all", "waker", "batch", "tray",
              "abandon-fold", "close-fold", "drop-fold", "comment-fold",
              "say-note", "Leave a note", 'id="inbox"', "Your messages",
              "waiting-view", "/say", "a-send", "a-word", "a-answer"].freeze

    def build_fixture
        super
        place("pic.svg" => "<svg/>")
        ledger("decide", "keep the lexer — it works", "--by", "user",
               "--date", "2026-11-19")
        ledger("piece", "new", *ROUTE, "--title", "port the lexer",
               "--for", "D1")
        ledger("close", "--abandon")
    end

    # The id of gamma's row, closed first; of delta's, closed after it;
    # of the live ledger alpha.
    def gamma
        "L#{@journal.db[:ledgers].where(project: "gamma").get(:id)}"
    end

    def delta = "L#{gamma[1..].to_i + 1}"

    def alpha = "L#{@journal.db[:ledgers].where(closed_at: nil).get(:id)}"

    # delta, finished and closed after gamma.
    def finish_delta
        path = File.join(@dir, "delta/.claude/LEDGER.md")
        [["new", *GOAL], ["ask", *QUESTION],
         ["answer", "O1", "--decision", "\"A = one\" — simple"],
         ["criterion", "D1", "--met", "seen"], ["close"]].each do |word, *rest|
            LedgerCommands.run(@journal, word, path, *rest)
        end
    end

    def closed(path)
        @signed ||= sign_in
        https path

        last_response.body
    end

    # The row ids the page links to, in its order.
    def listed(body) = body.scan(%r{<a href="/closed/(L\d+)">}).flatten

    # The page without its stylesheet and script, which name every
    # control the live page can have.
    def drawn(body) = body.gsub(%r{<(style|script)>.*?</\1>}m, "")

    def assert_read_only(body)
        shown = drawn(body)
        WRITES.each { refute_includes shown, it, "#{it} on a read-only page" }
        assert_includes shown, 'data-page="closed"'
        assert_equal 0, shown.scan("<form").length
    end
end
