# frozen_string_literal: true

require "rbconfig"
require_relative "helper"

# word-gate and skill-gate decide from the command's text, before the
# library or the bundle is loaded, whether the call could concern them:
# a plain command passes in a bare ruby that never loads Sequel, and a
# call that could concern them is still decided as before, through the
# launcher, which runs them without the bundle.
class FastExitTest < HookTest
    LIB = File.expand_path("../../../lib", __dir__)
    GEMFILE = File.expand_path("../../../Gemfile", __dir__)
    PROBE = <<~RUBY
        require "ledger/hooks/main"
        status = Ledger::Hooks.main(ARGV, out: $stderr, err: $stderr)
        loaded = $LOADED_FEATURES.grep(%r{ledger/(journal|hooks/(word|skill)_gate)})
        warn "status=\#{status} sequel=\#{defined?(Sequel).inspect} " \\
             "bundler=\#{defined?(Bundler).inspect} loaded=\#{loaded.size}"
    RUBY

    # -> the probe's stderr for hook NAME on a Bash COMMAND.
    def bare(name, command)
        payload = { tool_name: "Bash", tool_input: { command: },
                    cwd: PLACE, session_id: "s-fast" }
        journal = ENV.fetch("LEDGER_JOURNAL")
        _, err, = Bundler.with_unbundled_env do
            Open3.capture3({ "LEDGER_JOURNAL" => journal,
                             "BUNDLE_GEMFILE" => GEMFILE },
                           RbConfig.ruby, "-I", LIB, "-e", PROBE, "--", name,
                           stdin_data: JSON.generate(payload))
        end
        err
    end

    def test_a_plain_command_passes_both_gates_without_the_library
        %w[word-gate skill-gate].each do |name|
            assert_equal "status=0 sequel=nil bundler=nil loaded=0\n",
                         bare(name, "ls -l /tmp"), name
        end
    end

    def test_a_missing_command_passes_without_the_library
        assert_equal "status=0 sequel=nil bundler=nil loaded=0\n",
                     bare("word-gate", nil)
    end

    def test_a_command_that_could_concern_a_gate_loads_it
        assert_match(/ sequel="constant" .*loaded=[1-9]/,
                     bare("word-gate", "nice git commit -m x"))
        assert_match(/ sequel="constant" .*loaded=[1-9]/,
                     bare("skill-gate", "sh -c 'bin/ledger close /w/L.md'"))
    end

    def test_the_launcher_still_refuses_a_commit_without_a_word
        out, _, status = launch("word-gate",
                                { tool_name: "Bash", cwd: PLACE,
                                  tool_input: { command: "git commit -m x" } })

        assert_equal 0, status.exitstatus
        assert_equal "deny", JSON.parse(out).dig("hookSpecificOutput",
                                                 "permissionDecision")
    end

    def test_the_launcher_still_refuses_a_ledger_write_without_the_skill
        input = { command: "bin/ledger close x" }
        out, _, status = launch("skill-gate",
                                { tool_name: "Bash", cwd: PLACE,
                                  session_id: "s-fast",
                                  transcript_path: empty_transcript,
                                  tool_input: input })

        assert_equal 0, status.exitstatus
        assert_equal "deny", JSON.parse(out).dig("hookSpecificOutput",
                                                 "permissionDecision")
    end

    def empty_transcript
        File.join(@dir, "transcript").tap { File.write(it, "") }
    end
end
