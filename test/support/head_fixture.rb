# frozen_string_literal: true

require "digest"

require_relative "edit_record_file"
require_relative "ledger_commands"

# A ledger last written three hours ago whose session went on working
# 25 minutes past that write, for test/browser/head.cjs: the head of its
# page says when it was written and that it is stale. The session is
# linked to the ledger, its edit record beside the journal.
module HeadFixture
    GOAL = ["--goal", "say when the ledger was last written", "--title",
            "Last written", "--short", "last written",
            "--date", "2026-12-24"].freeze
    HOURS = 3 * 3_600_000
    PAST = 25 * 60_000

    def self.build(journal, address)
        journal.transaction do
            LedgerCommands.run(journal, "new", address, *GOAL)
            written = back_dated(journal, address)
            session(journal, address, written + PAST)
        end
    end

    # The ledger's events moved HOURS back; -> the time of the last.
    def self.back_dated(journal, address)
        events = journal.db[:events].where(ledger_id: id(journal, address))
        events.update(at: events.max(:at) - HOURS)
        events.max(:at)
    end

    def self.id(journal, address)
        place = File.dirname(address)
        journal.db[:ledgers].where(place:, closed_at: nil).get(:id)
    end

    # A session linked to the ledger whose edit record changed at MS.
    def self.session(journal, address, ms)
        id = "head-#{Digest::SHA1.hexdigest(address)[0, 10]}"
        db = journal.db
        db[:sessions].insert(session_id: id, cwd: File.dirname(address), at: ms)
        db[:session_ledgers].insert(session_id: id,
                                    ledger_id: id(journal, address))
        EditRecordFile.touch(journal.path, id, ms)
    end
end
