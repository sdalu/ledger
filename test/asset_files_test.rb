# frozen_string_literal: true

require "test_helper"
require_relative "support/asset_urls"
require_relative "support/ledger_fixture"

# The files of public/ the pages link: under a name that carries a digest
# of the bytes, kept for good, open to anyone, and the pages' policy that
# allows no inline script.
class AssetFilesTest < ViewerTest
    include AssetUrls
    include LedgerFixture

    INLINE = %r{<script(?![^>]*(?:src=|type="application/json"))}

    def test_a_page_links_its_files_by_a_name_with_a_digest
        sign_in
        https "/l/#{@lid}"
        body = last_response.body

        %w[viewer.css viewer.js favicon.svg].each do |file|
            stem, ext = file.split(".")

            refute_nil linked(body, stem, ext), file
        end
    end

    def test_a_page_holds_no_inline_script_or_style_element
        sign_in
        ["/", "/l/#{@lid}"].each do |path|
            https path

            refute_match(/<style/, last_response.body, path)
            refute_match INLINE, last_response.body, path
        end
    end

    def test_the_sign_in_page_links_its_files_and_they_need_no_session
        https "/sign-in"
        files = [linked(last_response.body, "viewer", "css"),
                 linked(last_response.body, "pages", "js")]

        assert_equal 2, files.compact.size
        files.each do |url|
            https url

            assert_predicate last_response, :ok?, url
        end
    end

    def test_the_policy_allows_the_scripts_of_its_own_origin_only
        policy = LedgerViewer::Headers::PAGE_CSP

        assert_includes policy, "script-src 'self';"
        assert_includes policy, "style-src 'self' 'unsafe-inline';"
        refute_match(/script-src[^;]*unsafe/, policy)
    end

    def test_a_file_is_the_one_in_public_and_open_to_anyone
        url = signed_in_link("viewer", "css")
        clear_cookies
        https url

        assert_equal File.binread(File.join(PUBLIC, "viewer.css")),
                     last_response.body.b
        assert_includes last_response.headers["Content-Type"], "text/css"
    end

    def test_a_file_is_kept_for_good
        https signed_in_link("viewer", "css")

        assert_equal KEPT, last_response.headers["Cache-Control"]
    end

    def test_the_script_is_served_with_its_icons_in
        sign_in
        https index_link("viewer", "js")

        assert_includes last_response.headers["Content-Type"], "javascript"
        refute_includes last_response.body, "__ICON_"
        assert_includes last_response.body, '<svg class="icon"'
    end

    def test_a_name_whose_digest_is_not_the_files_is_not_found
        sign_in
        ["/assets/viewer.#{"0" * 16}.css", "/assets/viewer.css",
         "/assets/nowhere.#{"a" * 16}.js", "/viewer.css", "/favicon.svg"]
            .each do |path|
                https path

                assert_equal 404, last_response.status, path
            end
    end

    def test_the_page_keeps_its_caching
        sign_in
        https "/"

        assert_equal "no-store", last_response.headers["Cache-Control"]
    end

    private

    def signed_in_link(stem, ext)
        sign_in
        index_link(stem, ext)
    end
end
