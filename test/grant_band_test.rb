# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_commands"
require_relative "support/tree_actions"

# The standing grant on the ledger's page: the band's data names it, the
# Revoke posts a `revoke` entry (an action on the ledger, no item) that a
# session files with `allow PATH --revoke --take N<n>`; it is refused when
# there is no grant to revoke or one is already asked.
class GrantBandTest < ViewerTest
    include TreeActions

    def allow(*) = LedgerCommands.run(@journal, "allow", @ledger, *)

    def band = document["band"]

    def revoke = act("revoke", "")

    def test_a_ledger_without_a_grant_has_none_in_the_band
        assert_nil band["grant"]
        assert_equal false, band["revoking"]
    end

    def test_the_band_names_the_grant_and_its_last_day
        allow("commit,push", "--until", "2999-12-31")

        assert_equal({ "actions" => %w[commit push], "until" => "2999-12-31" },
                     band["grant"])
    end

    def test_the_revoke_is_filed_as_an_entry_with_no_item
        allow("commit,push,merge")
        before = items
        revoke

        assert_equal 303, last_response.status
        assert_equal({ "ref" => nil, "action" => "revoke", "item" => "",
                       "text" => "" }, sent.last.except("id", "at"))
        assert_equal before, items
    end

    def test_the_grant_holds_until_a_session_files_the_revoke
        allow("commit,push,merge")
        revoke

        assert_equal true, band["revoking"]
        assert band["grant"], "the grant holds until a session files it"
    end

    def test_a_revoke_is_refused_when_there_is_no_grant
        before = counts
        revoke

        assert_equal 409, last_response.status
        assert_includes last_response.body, "no standing grant to revoke"
        assert_equal before, counts
    end

    def test_a_second_revoke_is_refused_until_the_first_is_filed
        allow("commit")
        revoke
        before = counts
        revoke

        assert_equal 409, last_response.status
        assert_includes last_response.body, "already sent and not filed"
        assert_equal before, counts
    end

    def test_a_revoke_naming_an_item_is_refused
        allow("commit")
        act("revoke", "P1")

        assert_equal 409, last_response.status
        assert_includes last_response.body, "it is about the ledger"
    end

    def test_the_session_files_the_revoke_with_the_command_it_is_listed_with
        allow("commit")
        revoke
        listed = LedgerCommands.run(@journal, "inbox", @ledger)

        assert_includes listed, "revoke the standing grant"
        assert_includes listed, "ledger allow PATH --revoke --take N"
        number = sent.last["id"]
        allow("--revoke", "--take", number)

        assert_nil band["grant"]
        assert_equal false, band["revoking"]
    end
end
