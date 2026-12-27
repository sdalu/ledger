# frozen_string_literal: true

require_relative "commands/helper"

# A take and a withdraw of one entry at once (Ledger::InboxWithdraw), each
# on a connection of its own: the write lock puts them in a line, exactly
# one wins, and the other is refused with its reason.
class InboxWithdrawRaceTest < CommandCase
    def send_note(text)
        Ledger::Inbox.append(@journal, BETA, [{ "text" => text }],
                             actor: "viewer:anna").first
    end

    ROUNDS = 12

    # One round: a session's take and the user's withdraw of the same entry
    # start together, each on a connection of its own. -> [take, withdraw]
    # outcomes, each :won or the refusal's words.
    def race(id)
        gate = Queue.new
        taker = Thread.new { gate.pop && taking(id) }
        taken = Thread.new { gate.pop && withdrawing(id) }
        2.times { gate << true }
        [taker.value, taken.value]
    end

    def taking(id)
        out = StringIO.new
        err = StringIO.new
        code = Ledger::CLI.run(["take", BETA, id], out:, err:)
        code.zero? ? :won : err.string
    end

    def withdrawing(id)
        journal = Ledger::Journal.open
        Ledger::InboxWithdraw.call(journal, BETA, id, actor: "viewer:anna")
        :won
    rescue Ledger::Refused => e
        e.message
    ensure
        journal.close
    end

    def test_a_take_and_a_withdraw_at_once_have_one_winner
        ROUNDS.times do |round|
            id = send_note("round #{round}")
            took, withdrew = race(id)

            assert_equal 1, [took, withdrew].count(:won), [took, withdrew]
            check_outcome(id, took, withdrew)
        end
    end

    def check_outcome(id, took, withdrew)
        row = db[:inbox_entries].where(n: id[1..].to_i).first
        if took == :won
            refute_nil row[:taken_id]
            assert_includes withdrew, "#{id} is already taken by"
        else
            assert_nil row
            assert_includes took, "#{id} was withdrawn by the user"
        end
    end
end
