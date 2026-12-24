# frozen_string_literal: true

require_relative "threads_report_case"

# `threads-report`'s measures: the baseline beside the window's, the
# polls counted in the transcripts of the window's sessions per active
# hour, the others not measured yet.
class ThreadsReportPollsTest < ThreadsReportCase
    def test_the_baseline_stands_beside_the_window_s_measure
        json = json("--since", "2026-12-10")

        assert_equal({ "name" => "poll", "baseline" => 0.66, "window" => nil },
                     mechanism(json, "polls")["measure"])
        assert_equal 0.04, mechanism(json, "freshness")["measure"]["baseline"]
        assert_nil mechanism(json, "threads")["measure"]
        assert_equal @baseline, json["baseline"]
    end

    def test_polls_are_counted_per_active_hour_in_the_sessions_transcript
        transcript("s1", [["10:00", "remains?"], ["10:10", "status?"],
                          ["10:20", "go on"]])
        polls = mechanism(json("--since", "2026-12-10"), "polls")

        assert_in_delta 6.0, polls["measure"]["window"]
    end

    def test_a_pause_over_half_an_hour_is_not_active_time
        transcript("s1", [["10:00", "remains?"], ["10:10", "go on"],
                          ["12:00", "status?"], ["12:10", "go on"]])
        polls = mechanism(json("--since", "2026-12-10"), "polls")

        assert_in_delta 6.0, polls["measure"]["window"]
    end

    def test_a_message_before_the_window_is_not_counted
        transcript("s1", [["10:00", "go on"], ["10:20", "status?"]],
                   day: "2026-12-09")
        polls = mechanism(json("--since", "2026-12-10"), "polls")

        assert_nil polls["measure"]["window"]
    end

    def test_no_transcript_is_not_measured_yet
        polls = mechanism(json("--since", "2026-12-10"), "polls")

        assert_nil polls["measure"]["window"]
    end

    private

    # A transcript of the session whose user messages are MESSAGES, each
    # [HH:MM, text], on DAY.
    def transcript(session, messages, day: "2026-12-10")
        dir = File.join(@dir, "claude", "projects", "p")
        FileUtils.mkdir_p(dir)
        lines = messages.map do |time, text|
            JSON.generate(type: "user", origin: { kind: "human" },
                          timestamp: "#{day}T#{time}:00Z",
                          message: { content: text })
        end
        File.write(File.join(dir, "#{session}.jsonl"), lines.join("\n"))
    end
end
