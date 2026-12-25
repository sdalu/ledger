# frozen_string_literal: true

require "fileutils"
require "json"
require "securerandom"
require "time"

# The two sessions a carried word involves, as synthetic transcripts
# (never a real one): this session, in which the user grants a carrier
# and the carrier's peer message arrives, and the carrier's, in which the
# user typed the word. A test builds the world it wants with `world`;
# every part has a default that is an accepted carried word, and each
# test breaks one.
#
# The including test answers `sessions` (the sessions table's dataset)
# and `own_session`, the id of this session.
module CarriedWorld
    CARRIER = "carrier-session-0001"
    SOCKET = "/run/xdg/user/cc-socks/1191.sock"
    CARRIER_CWD = "/work/skills"
    MESSAGE = "11111111-2222-3333-4444-555555555555"
    OWN_DIR = "-work-own"

    # A time SECONDS from now, as a transcript writes it.
    def stamp(seconds) = (Time.now.utc + seconds).iso8601(3)

    # A record the user typed (origin human) in a session.
    def typed(text, seconds, uuid: nil, **marks)
        { type: "user", timestamp: stamp(seconds),
          message: { role: "user", content: text },
          origin: { kind: "human" }, uuid: uuid || SecureRandom.uuid,
          **marks }
    end

    # A peer message of NAME arriving on SOCKET.
    def peer(seconds, name: "Skills", socket: SOCKET)
        { type: "user", timestamp: stamp(seconds), isMeta: true,
          message: { role: "user", content: "From #{name}: relayed" },
          origin: { kind: "peer", from: "uds:#{socket}", msg_id: "m-1",
                    name:, fromMode: "prompting" } }
    end

    # The word the user typed to the carrier.
    def word(text = "Ledger: start P1", seconds = 60, **)
        typed(text, seconds, uuid: MESSAGE, **)
    end

    def grant(seconds = 10) = typed("@Skills carry my word", seconds)
    def revoke(seconds = 20) = typed("@Skills stop carrying my word", seconds)

    # Writes the transcript of SESSION under the project directory DIR.
    def transcript_of(session, dir, records)
        path = File.join(ENV.fetch("CLAUDE_CONFIG_DIR"), "projects", dir,
                         "#{session}.jsonl")
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, records.map { JSON.generate(it) }.join("\n"))
        path
    end

    def project_dir(cwd) = cwd.gsub(/[^A-Za-z0-9]/, "-")

    # The sessions row of the carrier, SECONDS from now.
    def register(seconds = -5000, session: CARRIER, socket: SOCKET,
                 cwd: CARRIER_CWD)
        sessions.insert(session_id: session, socket:, cwd:,
                        at: ((Time.now.to_f + seconds) * 1000).to_i)
    end

    # Both transcripts and the sessions row; each keyword replaces its
    # default: `grants` and `peers` (records of this session), `words`
    # (records of the carrier's), `row` (false: no sessions row).
    def world(grants: [grant], peers: [peer(40)], words: [word], row: true)
        transcript_of(own_session, OWN_DIR, grants + peers)
        @carrier_path = transcript_of(CARRIER, project_dir(CARRIER_CWD), words)
        register if row
    end
end
