# frozen_string_literal: true

require "json"

require_relative "helper"

# Every event of every mechanism has a writer, and `threads-report`
# shows each. The list of events with no writer is a scan of lib/: an
# event is written when its name stands, as a word of code (comments
# left out), in a file that records threads events, that is one that
# names ThreadsEvents or one of the `user-ask` command files, whose
# events go through UserAsk#note. The scan finds a name nowhere in the
# code, not that the code reaches it: that is what the test of each
# event does (`threads_life_test.rb` for the life of a thread, and the
# tests of the command, hook or page that writes each of the others).
class ThreadsWritersTest < CommandCase
    LIB = File.expand_path("../../../lib", __dir__)
    DEFINING = %w[ledger/threads_events.rb ledger/threads_report.rb
                  ledger/commands/threads_report.rb
                  ledger/commands/threads_report_view.rb].freeze

    # [mechanism, event] pairs of MECHANISMS (a Hash) that no file of
    # FILES (path => text) writes.
    def unwritten(mechanisms, files)
        recording = files.select do |path, text|
            text.include?("ThreadsEvents") || path.include?("/user_ask")
        end
        code = recording.values.map { code(it) }
        pairs(mechanisms).reject { |_, event| written?(event, code) }
    end

    def pairs(mechanisms)
        mechanisms.flat_map { |name, found| found.events.map { [name, it] } }
    end

    # Whether EVENT stands as a word in one of the CODE texts.
    def written?(event, code)
        word = /(?<![\w-])#{Regexp.escape(event)}(?![\w-])/
        code.any? { word.match?(it) }
    end

    # TEXT without its comment lines.
    def code(text) = text.lines.grep_v(/\A\s*#/).join

    def lib_files
        Dir.glob("**/*.rb", base: LIB).reject { DEFINING.include?(it) }
           .to_h { [it, File.read(File.join(LIB, it))] }
    end

    def test_every_event_of_every_mechanism_has_a_writer
        found = unwritten(Ledger::ThreadsEvents::MECHANISMS, lib_files)

        assert_empty found
    end

    def test_the_scan_finds_an_event_nobody_writes
        mechanisms = { "asks" => Ledger::ThreadsEvents::Mechanism.new(
            %w[made never-made], [], nil
        ) }
        files = { "a.rb" => "ThreadsEvents.record(event: \"made\")\n",
                  "b.rb" => "# never-made, said in a comment\n" }

        assert_equal [%w[asks never-made]], unwritten(mechanisms, files)
    end

    def test_the_scan_leaves_out_a_file_that_records_nothing
        mechanisms = { "asks" => Ledger::ThreadsEvents::Mechanism.new(
            %w[made], [], nil
        ) }

        assert_equal [%w[asks made]],
                     unwritten(mechanisms, "a.rb" => "status = \"made\"\n")
    end

    # Every event written once, on this ledger, as the report counts it.
    def test_the_report_lists_every_mechanism_and_counts_every_event
        pairs(Ledger::ThreadsEvents::MECHANISMS).each { record(*it) }
        report = JSON.parse(ok("threads-report", "--json"))["mechanisms"]
        names = report.map { it["mechanism"] }

        assert_equal Ledger::ThreadsEvents::MECHANISMS.keys, names
        report.flat_map { it["events"].to_a }.each do |event, n|
            assert_equal 1, n, event
        end
    end

    def record(mechanism, event)
        assert Ledger::ThreadsEvents.record(
            mechanism:, event:, ledger_id: @beta, path: @journal.path
        )
    end
end
