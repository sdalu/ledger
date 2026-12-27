# frozen_string_literal: true

require "ledger/inbox_action"

module Ledger
    # A tree action entry as `ledger inbox` prints it (InboxAction): the
    # words that head it, its text, and under `file it:` the exact command
    # of each way a session files it, `--take N<n>` filled in.
    #
    #     InboxActionShow.commands(entry, 7)
    #     # => ["ledger merge PATH P3 --into P5 --take N7"]
    module InboxActionShow
        # The command that re-parents an item, by its letter.
        REPARENT = { "G" => "goal", "P" => "piece", "O" => "ask",
                     "Z" => "edit" }.freeze
        # What a session does after filing a done-and-back.
        BACK = ["then write its parent: the return point is taken once " \
                "the parent is written after it"].freeze
        # The method that gives the commands of each action.
        WAYS = { "re-parent" => :reparent, "park" => :park, "merge" => :merge,
                 "not-a-thread" => :drop, "open-here" => :open_here,
                 "done-and-back" => :done, "supersede" => :supersede,
                 "open" => :open_line, "keep" => :keep,
                 "acted-on" => :acted, "revoke" => :revoke }.freeze

        module_function

        # The words that head ENTRY.
        def about(entry)
            format(InboxAction::KINDS.fetch(entry["action"]).verb,
                   entry.transform_keys(&:to_sym))
        end

        # The lines under the head: the text, then how a session files
        # ENTRY, number N.
        def body(entry, n)
            lines = entry["text"].to_s.split(InboxAction::ONE_LINE)
            [*lines, *commands(entry, n).map { "file it: #{it}" },
             *(BACK if entry["action"] == "done-and-back")]
        end

        # Every way ENTRY is filed, the exact command of each.
        def commands(entry, n)
            send(WAYS.fetch(entry["action"]), entry, "--take N#{n}")
                .then { Array(it).map { |words| "ledger #{words}" } }
        end

        def reparent(entry, take)
            item = entry["item"]
            "#{REPARENT.fetch(item[0])} PATH #{item} --parent " \
                "#{entry["parent"]} #{take}"
        end

        def park(entry, take)
            why = entry["text"].to_s.strip
            wait = why.empty? ? entry["trigger"] : why
            "piece PATH #{entry["item"]} --status deferred --until " \
                "#{quote(wait)} --trigger #{quote(entry["trigger"])} #{take}"
        end

        def merge(entry, take)
            "merge PATH #{entry["item"]} --into #{entry["into"]} #{take}"
        end

        def drop(entry, take)
            "not-a-thread PATH #{entry["item"]} --why " \
                "#{quote(entry["text"])} #{take}"
        end

        def open_here(entry, take)
            title = quote(entry["text"])
            parent = entry["item"]
            where = place(entry)
            ["piece PATH new --title #{title} --parent #{parent}#{where} " \
             "--route ROUTE #{take}",
             "noticed PATH #{title} --parent #{parent}#{where} #{take}"]
        end

        # ` --next TEXT --return TEXT` of an open-here that gave them.
        def place(entry)
            %w[next return].filter_map do |name|
                " --#{name} #{quote(entry[name])}" unless
                    entry[name].to_s.empty?
            end.join
        end

        def done(entry, take)
            "piece PATH #{entry["item"]} --status verified --verified-by " \
                "WHO --evidence WHAT #{take}"
        end

        # A noticed line opened: the thread written from it, then the line
        # retired in the write that takes the entry.
        def open_line(entry, take)
            retire = "&& ledger retire PATH #{entry["item"]} --why " \
                     "'opened as CODE' #{take}"
            ["piece PATH new --title TITLE --route ROUTE #{retire}",
             "ask PATH QUESTION --title TITLE #{retire}"]
        end

        def keep(entry, take)
            "edit PATH #{entry["item"]} --keep #{quote(entry["text"])} #{take}"
        end

        def revoke(_entry, take) = "allow PATH --revoke #{take}"

        def acted(entry, take)
            "user-ask PATH #{entry["item"]} --acted #{take}"
        end

        def supersede(entry, take)
            "user-ask PATH #{entry["item"]} --by #{entry["by"]} #{take}"
        end

        # TEXT as one shell word.
        def quote(text)
            text = text.to_s
            return text if text.match?(%r{\A[\w.,:/@%+=-]+\z})

            "'#{text.gsub("'", "'\\\\''")}'"
        end
    end
end
