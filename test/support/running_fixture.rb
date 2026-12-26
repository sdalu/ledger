# frozen_string_literal: true

require_relative "ledger_fixture"

# The ledger and the readers of the running icon's tests: gamma with one
# piece, P1, and its card read as the viewer draws it.
module RunningFixture
    include LedgerFixture

    PIECE = ["new", "--title", "Port the runner", "--route",
             "opus, effort: high", "--no-picture", "internal"].freeze
    RUN = /<span class="run is-(\w+)" role="img" title="([^"]*)"/

    def setup
        super
        ledger("piece", *PIECE)
    end

    def out = ledger("piece", "P1", "--status", "out", "--session", "s1")

    def head
        sign_in
        https "/l/#{@lid}/cards"
        last_response.body[%r{<li[^>]* id="piece-P1".*?</h3>.*?</span></div>}m]
    end

    def write(*fields)
        Ledger::Delegates.append("s1", *fields, journal: @journal.path)
    end

    # One session's delegate seen on P1: its agent first called AGO
    # minutes ago, the last call being LAST minutes ago, of TOOL.
    def seen(ago: 1, last: 1, tool: "Edit", gate: "")
        now = (Time.now.to_f * 1000).to_i
        write("B", now - (ago * 60_000), "a1", @ledger, "P1", "[]")
        write("C", now - (last * 60_000), "a1", "pre", tool, gate)
    end

    # The head of P1's word card, the piece waiting on its commit word.
    def word_head
        sign_in
        https "/l/#{@lid}/cards"
        last_response.body[%r{<li[^>]* id="p-P1".*?</h3>.*?</span></div>}m]
    end

    def awaiting_commit
        out
        ledger("piece", "P1", "--status", "verified", "--verified-by", "me",
               "--evidence", "suite green")
        ledger("piece", "P1", "--awaits", "commit", "--problem", "uncommitted",
               "--risk", "3/10 — small")
    end
end
