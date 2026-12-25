# frozen_string_literal: true

require_relative "helper"
require_relative "../../support/viewer_stub"

# The status line a hook shows says `viewer down` while the probe finds
# the viewer down, unless the session filed the user's word that it is up.
class ViewerDownTest < HookTest
    ID = "sess-viewer"

    def setup
        @kept = ENV.fetch("LEDGER_VIEWER_URL", nil)
        super
        write("import") { piece(it, status: "out") }
    end

    def teardown
        ENV["LEDGER_VIEWER_URL"] = @kept
        super
    end

    def shown = json(hook("status-stop", session_id: ID))["systemMessage"]

    def test_a_viewer_down_is_said_in_the_line_shown
        ViewerStub.run(:gone) do |stub|
            ENV["LEDGER_VIEWER_URL"] = stub.url

            assert_match(/ · viewer down\z/, shown)
        end
        assert_equal [ID], db[:outcomes].where(rule: "replies.viewer-down")
                                        .select_map(:session)
    end

    def test_a_viewer_up_is_not
        ViewerStub.run(:ok) do |stub|
            ENV["LEDGER_VIEWER_URL"] = stub.url

            refute_match(/viewer down/, shown)
        end
    end

    def test_the_word_of_the_session_ends_the_mark
        ViewerStub.run(:gone) do |stub|
            ENV["LEDGER_VIEWER_URL"] = stub.url
            Ledger::ViewerState.say_up(ID, @journal.path)

            refute_match(/viewer down/, shown)
        end
    end
end
