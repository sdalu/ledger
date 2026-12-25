# frozen_string_literal: true

require_relative "helper"

# The fixture of the thread-life tests: writes on BETA each at a time of its
# own, so that the order of the events is the order of the rows.
class ThreadsLifeCase < CommandCase
    DAY = 86_400_000
    T0 = (Time.new(2026, 12, 20).to_r * 1000).to_i

    def setup
        super
        @clock = T0
    end

    # One write on BETA, a minute after the last.
    def beta(command = "piece", &)
        @clock += 60_000
        Ledger::Write.run(@journal, BETA, command, [], at: @clock, &)
    end

    def new_piece(**)
        beta { |change| piece(change, **) }
    end

    # [rule, ref, detail] of the rows written since the last call.
    def rows
        @seen ||= 0
        all = db[:outcomes].where(kind: "threads").order(:id)
                           .select_map(%i[rule ref detail])
        all.drop(@seen).tap { @seen = all.size }
    end

    # Only the rows of the mechanism `return-points`.
    def points = rows.select { it[0].start_with?("return-points") }

    # P<n> written, nothing else changed.
    def touch(n)
        beta do |change|
            row = change.row(:pieces, n:, ledger_id: @beta)
            change.update(:pieces, row[:id], title: "#{row[:title]}.")
        end
    end

    def status(n, status, **)
        beta do |change|
            row = change.row(:pieces, n:, ledger_id: @beta)
            change.update(:pieces, row[:id], status:, **)
        end
    end

    # P<n> given a parent, a return point and, when it has one, a trigger.
    def arm(ref, parent: nil, return_point: nil, trigger: nil)
        beta do |change|
            step = ("go on" if return_point)
            Ledger::TreeWrite.new(change).apply(ref, parent:, return_point:,
                                                     trigger:, next_step: step)
        end
    end
end
