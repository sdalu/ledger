# frozen_string_literal: true

require "json"

module LedgerViewer
    # What the watcher saw move, newest last, the last SIZE of them, each
    # with an event id "BOOT-N": BOOT names this log, N counts from 1. A
    # client that holds an id resumes from it (`after`); an id of another
    # log, or older than what is kept, cannot be resumed.
    class ChangeLog
        SIZE = 500

        # `ledger` the URL id, `version` its version (nil: no longer live),
        # `changed` the item codes its events touched, `stamp` the stamp of
        # that ledger alone (Render::Stamp), which its page holds.
        Change = Data.define(:id, :ledger, :version, :changed, :stamp) do
            def event = "ledger"
            def data = JSON.generate(ledger:, version:, changed:, stamp:)
        end

        # The one event that says everything may have moved.
        Reset = Data.define(:id) do
            def event = "reset"
            def data = "{}"
        end

        def initialize(boot: (Time.now.to_f * 1000).to_i.to_s(36))
            @boot = boot
            @count = 0
            @kept = []
        end

        def add(**move)
            @count += 1
            @kept.shift if @kept.length >= SIZE
            @kept << Change.new(id: id(@count), **move)
            @kept.last
        end

        # The id of the last change.
        def last_id = id(@count)

        def reset = Reset.new(id: last_id)

        # The changes after the one named ID, or nil when ID is not of this
        # log or is older than the first kept.
        def after(id)
            boot, count = id.to_s.split("-", 2)
            count = Integer(count, exception: false)
            return unless boot == @boot && count && count <= @count
            return if count < @count - @kept.length

            @kept.last(@count - count)
        end

        private

        def id(count) = "#{@boot}-#{count}"
    end
end
