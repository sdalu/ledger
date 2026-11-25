# frozen_string_literal: true

require "fileutils"

# The transcripts and calls of delegate-seen's tests: a delegate's own
# transcript beside the session's, its first line the brief.
module DelegateTranscripts
    SESSION = "s-77"
    GATES = "Gates: `bundle exec rake` green; then ONLY=chrome browser_run"

    def main = File.join(@dir, "main.jsonl")

    # The transcript of AGENT, whose first line is its brief, as the
    # harness writes it beside the session's.
    def transcript(agent, ref, gates: GATES, path: nil)
        path ||= "#{main.delete_suffix(".jsonl")}/subagents/agent-#{agent}" \
                 ".jsonl"
        head = "Piece: #{self.class::ADDRESS} #{ref}" if ref
        brief = ["BRIEF", "Task: x", head,
                 gates, "", "Body"].compact.join("\n")
        entry = { type: "user", message: { role: "user", content: brief } }
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, "#{JSON.generate(entry)}\n{\"second\":1}\n")
        path
    end

    def call(agent, tool = "Read", event: "PreToolUse", **input)
        hook("delegate-seen", session_id: SESSION, agent_id: agent,
                              transcript_path: main, tool_name: tool,
                              hook_event_name: event, tool_input: input)
    end

    def lines = Ledger::Delegates.lines(SESSION)

    def seen(ref) = Ledger::Delegates.read[[self.class::ADDRESS, ref]]
end
