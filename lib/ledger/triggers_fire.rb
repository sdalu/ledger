# frozen_string_literal: true

module Ledger
    module Triggers
        # When the event a trigger names has happened (Reader mixes it in):
        # one method for each kind of the list, each answering the time in
        # ms of the first such event after the one that armed the trigger,
        # or nil. ARMED is the change that wrote the trigger (History).
        module Fire
            private

            # When the event the SPEC names happened after ARMED; nil when it
            # has not.
            def fired(spec, armed)
                arg = spec.args.first
                case spec.kind
                when "state" then reached(spec.args, armed)
                when "commit" then commit(armed)
                when "peer" then @history.first_by(arg, armed.id)
                when "session" then session(arg, armed)
                when "date" then day(arg)
                end
            end

            def reached(args, armed)
                ref, state = args
                row = item(ref) or return

                table = ref.start_with?("P") ? "pieces" : "questions"
                @history.changes(table, row[:id]).find do |change|
                    change.id > armed.id && reaches?(change, table, state)
                end&.at
            end

            def item(ref)
                rows = @snapshot.pieces if ref.start_with?("P")
                rows ||= @snapshot.questions
                rows.find { "#{ref[0]}#{it[:n]}" == ref }
            end

            def reaches?(change, table, state)
                return false unless change.after

                if table == "pieces"
                    change.after["status"] == state &&
                        change.before&.fetch("status") != state
                else
                    change.after["closed_at"] &&
                        !change.before&.fetch("closed_at")
                end
            end

            # The first commit recorded on a piece after ARMED.
            def commit(armed)
                @history.changes("piece_commits").find do |change|
                    change.id > armed.id && change.before.nil?
                end&.at
            end

            # The first session other than the one that armed the trigger
            # seen in PLACE (or below it) since: the time it was last seen
            # there, a session's row being kept up as it writes.
            def session(place, armed)
                return unless @db.table_exists?(:sessions)

                rows = @db[:sessions].where { at > armed.at }
                                     .select_map(%i[session_id cwd at])
                rows.filter_map do |id, cwd, at|
                    at if "session:#{id}" != armed.actor &&
                          (cwd == place || cwd.start_with?("#{place}/"))
                end.min
            end

            # Midnight of DAY, local time, once it has come.
            def day(text)
                at = Time.new(*text.split("-").map(&:to_i)).to_i * 1000
                at if at <= @now
            end
        end
    end
end
