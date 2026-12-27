# frozen_string_literal: true

require "test_helper"
require_relative "support/ledger_commands"
require_relative "support/pane_page"

# What the user sent and no session has filed, taken back from the pane: a
# Withdraw beside each such entry, the route that removes it (only while
# no session has taken it), and what it said handed back to its form.
class ThreadsWithdrawTest < ViewerTest
    include PanePage

    def comment(id, text)
        post_form(form_of(pane(id), 'data-form="comment"'), [["text", text]])
        sent.last["id"]
    end

    def withdraw(id, **) = say([["entry", id]], route: "withdraw", **)

    def sent_ids = sent.map { it["id"] }

    def withdraws(html) = html.scan(/<form [^>]*data-withdraw="(N\d+)"/)

    def test_a_sent_entry_is_listed_with_a_withdraw_in_the_line_and_the_fold
        id = comment("P14", "a thought")
        html = pane("P14")

        assert_equal [[id], [id]], withdraws(html)
        assert_includes html, %(action="/l/#{@lid}/withdraw")
        assert_includes html, ">Withdraw #{id}</button>"
    end

    def test_an_entry_a_session_took_has_no_withdraw
        id = comment("P14", "a thought")
        LedgerCommands.run(@journal, "take", @ledger, id)

        assert_empty withdraws(pane("P14"))
    end

    def test_a_withdraw_removes_the_entry_and_goes_back_to_the_inbox
        withdraw(comment("P14", "a thought"))

        assert_equal 303, last_response.status
        assert_equal "/l/#{@lid}#inbox", last_response.headers["Location"]
        assert_empty sent
    end

    def test_a_withdraw_is_one_event_of_the_viewer
        withdraw(comment("P14", "a thought"))
        event = @journal.db[:events].order(:id).last

        assert_equal "withdraw", event[:command]
        assert_match(/\Aviewer:/, event[:actor])
    end

    def test_the_form_is_back_once_the_entry_is_withdrawn
        withdraw(comment("P14", "a thought"))

        assert_equal 1, forms(pane("P14"), 'data-form="comment"').length
    end

    def test_a_taken_entry_is_refused_naming_the_session
        id = comment("P14", "a thought")
        LedgerCommands.run(@journal, "take", @ledger, id)
        withdraw(id)

        assert_equal 409, last_response.status
        assert_includes last_response.body, "#{id} is already taken by"
        assert_equal [id], sent_ids
    end

    def test_an_entry_withdrawn_twice_and_an_unknown_one_are_refused
        id = comment("P14", "a thought")
        withdraw(id)
        withdraw(id)

        assert_equal 409, last_response.status
        assert_includes last_response.body, "#{id} was withdrawn already"
        withdraw("N99")

        assert_includes last_response.body, "no inbox entry N99"
    end

    def test_a_withdraw_needs_the_token_and_the_origin
        id = comment("P14", "a thought")
        withdraw(id, token: "stale")

        assert_equal 403, last_response.status
        withdraw(id, headers: { "HTTP_SEC_FETCH_SITE" => "cross-site" })

        assert_equal 403, last_response.status
        assert_equal [id], sent_ids
    end

    def restore(html, id)
        form = forms(html, %(data-withdraw="#{id}")).first
        JSON.parse(CGI.unescapeHTML(form[/data-restore="([^"]*)"/, 1]))
    end

    def test_a_comment_hands_its_text_back_without_the_note_prefix
        id = comment("P14", "a thought")
        spec = restore(pane("P14"), id)

        assert_equal ["comment", "a thought"],
                     [spec["form"], spec["fields"]["text"]]
    end

    def test_a_tree_action_hands_its_fields_back_to_its_own_form
        post_form(form_of(pane("P14"), 'data-action="re-parent"'),
                  [%w[parent G2]])
        spec = restore(pane("P14"), sent.last["id"])

        assert_equal %w[tree re-parent G2],
                     [spec["form"], spec["action"], spec["fields"]["parent"]]
    end

    def test_an_answer_hands_its_choice_and_words_back
        post_form(form_of(pane("O1"), 'data-form="answer"'),
                  [["choice", "A = outline; none"], %w[text why]])
        spec = restore(pane("O1"), sent.last["id"])

        assert_equal ["answer", "A = outline; none", "why"],
                     [spec["form"], spec["fields"]["choice"],
                      spec["fields"]["text"]]
    end
end
