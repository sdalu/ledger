# frozen_string_literal: true

require "test_helper"
require_relative "support/asset_urls"
require_relative "support/ledger_fixture"

# The files of public/ under a prefix (Config#prefix): a page links them
# under it, they are served there, and what they write as a root-relative
# URL in an attribute carries it, as the pages' do.
class AssetPrefixTest < ViewerTest
    include AssetUrls
    include LedgerFixture

    PREFIX = "/ledger"

    def setup
        super
        config = Fixture.config(@dir, prefix: PREFIX)
        web = LedgerViewer::Web.configured(config, journal: @journal).new
        @app = LedgerViewer::Mount.at(PREFIX, web)
        token = LedgerViewer::Accounts.invite(@db, "alice")
        post_json("#{PREFIX}/session/invite", token:,
                                              password: Fixture::PASSWORD)
        post_json("#{PREFIX}/session/password",
                  name: "alice", password: Fixture::PASSWORD)
    end

    def test_a_page_links_its_files_under_the_prefix
        https "#{PREFIX}/l/#{@lid}"

        %w[viewer.css viewer.js favicon.svg].each do |file|
            stem, ext = file.split(".")

            refute_nil linked(last_response.body, stem, ext, PREFIX), file
        end
    end

    def test_a_file_is_served_under_the_prefix_with_its_urls_prefixed
        https "#{PREFIX}/l/#{@lid}"
        https linked(last_response.body, "threads_band", "js", PREFIX)

        assert_predicate last_response, :ok?
        assert_includes last_response.body, %(<a href="#{PREFIX}/">)
    end

    def test_a_name_whose_digest_is_not_the_files_is_not_found
        https "#{PREFIX}/assets/viewer.#{"0" * 16}.js"

        assert_equal 404, last_response.status
    end
end
