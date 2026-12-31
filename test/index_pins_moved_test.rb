# frozen_string_literal: true

require "json"

require "test_helper"
require_relative "support/index_fixture"

# The pins (where the session wrote last, one "you were here" at the top,
# Resume by project, the dormant mark) and what moved since the user
# marked a ledger seen.
class IndexPinsMovedTest < ViewerTest
    include IndexFixture

    def setup
        super
        @journal.transaction { world }
    end

    def test_each_row_carries_its_pin_and_the_band_the_newest
        html = page

        chip = %(<span class="code[^"]*"[^>]*><span class="l">P</span>) +
               %(<span class="n">1</span></span>)
        assert_match(/◉ #{chip}/, row(html, @figures))
        here = %(◎ You were here: <a class="pk" )
        assert_includes html, "#{here}href=\"/l/#{lid(@figures)}#outline/P1\""
    end

    def test_resume_has_one_row_for_each_project_with_its_last_item
        model = JSON.parse(page[%r{data-rail-data[^>]*>(.*?)</script>}m, 1])
        resume = model.dig("rail", "resume").map { |row| row["lid"] }
        node = model["ledgers"].find { it["lid"] == lid(@figures) }

        assert_equal [lid(@figures)], resume
        assert_equal "P1", node["pin"]["id"]
    end

    def test_a_ledger_not_written_for_a_week_with_waits_is_dormant
        other = address("other")
        @journal.transaction do
            at(200) do
                make(other, GOALS.first)
                ledger("ask", other, *question("Older"))
            end
        end

        assert_includes row(page, other), "dormant <span data-age>8 days</span>"
        refute_includes row(page, @figures), "dormant"
    end

    def test_a_ledger_never_marked_says_nothing_of_what_moved
        html = page

        assert_includes html, "Never marked seen (3)"
        assert_includes html, "Mark a ledger seen to count what moved."
    end

    def test_what_moved_since_the_mark_is_split_for_you_and_moved
        mark(@thesis)
        @journal.db[:outcomes].update(at: 1)
        html = page[%r{id="since".*?</section>}m]

        assert_includes html, "for you"
        assert_includes html, "Which template"
        assert_includes html, "moved"
        assert_includes html, %(data-seen="#{lid(@thesis)}")
    end

    def test_the_mark_is_posted_and_empties_the_list
        mark(@thesis)

        assert_equal 204, last_response.status
        since = page[%r{id="since".*?</section>}m]

        refute_includes since, %(data-seen-row="#{lid(@thesis)}")
    end

    private

    def mark(address)
        html = page
        token = html[/data-token="(\h+)"/, 1]
        body = URI.encode_www_form(token:)
        https("/l/#{lid(address)}/seen", :post, body,
              { "CONTENT_TYPE" => "application/x-www-form-urlencoded",
                "HTTP_ORIGIN" => "https://localhost" })
    end
end
