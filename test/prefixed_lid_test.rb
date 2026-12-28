# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_fixture"

# A ledger page says which ledger it is of in its own markup, so that its
# script does not read it off an address that a prefix has changed.
class PrefixedLidTest < ViewerTest
    include LedgerFixture

    PREFIX = "/ledger"

    def test_the_threads_page_under_a_prefix_carries_its_ledger_id
        config = Fixture.config(@dir, prefix: PREFIX)
        @app = LedgerViewer::Mount.at(
            PREFIX, LedgerViewer::Web.configured(config, journal: @journal).new
        )
        sign_in_under_prefix
        https "#{PREFIX}/l/#{@lid}"

        assert_predicate last_response, :ok?
        assert_includes last_response.body,
                        %(id="threads" class="threads shell" data-lid="#{@lid}")
    end

    def test_the_script_takes_the_ledger_from_the_page_not_the_address
        source = File.read(File.join(@config.public_dir, "viewer.js"))

        assert_includes source, "getElementById('threads')?.dataset.lid"
        refute_includes source, "location.pathname.match(/^\\/l/"
    end

    private

    def sign_in_under_prefix
        token = LedgerViewer::Accounts.invite(@db, "alice")
        post_json("#{PREFIX}/session/invite", token:,
                                              password: Fixture::PASSWORD)
        post_json("#{PREFIX}/session/password",
                  name: "alice", password: Fixture::PASSWORD)
    end
end
