# frozen_string_literal: true

module Ledger
    module Checks
        # criterion-goal-done: a criterion that is not met (unmarked, or
        # marked not met) whose goal is done. A warning rule that announces
        # one note per goal and has no problems, so that neither a plain
        # check, `--final` nor the write path ever fails on it: the goal is
        # over and its criterion is still open, which asks the user to mark
        # it met or not met with its reason, or to tie it to the goal now
        # served.
        class CriterionGoal
            RULE = "criterion-goal-done"
            HINTS = {
                RULE =>
                    "a criterion is still unmet though its goal is done: " \
                    "mark it with `bin/ledger criterion PATH D<n> --met " \
                    "EVIDENCE` or `--unmet WHY`, or tie it to the goal now " \
                    "served with `--goal G<n>`; a warning only"
            }.freeze

            def problems(_derive) = []
            def final(_derive) = []
            def compared(_derive) = []

            # The criteria unmet under each done goal, one line per goal;
            # none when there are none.
            def notes(derive)
                rows = derive.snapshot
                done = rows.goals.reject { it[:done_at].nil? }
                done.filter_map { note(it, rows.criteria) }
            end

            private

            def note(goal, criteria)
                open = criteria.select do |row|
                    row[:goal_id] == goal[:id] && row[:mark] != "x"
                end
                return if open.empty?

                "#{open.map { "D#{it[:n]}" }.join(", ")} unmet, but " \
                    "G#{goal[:n]} is done"
            end
        end
    end
end
