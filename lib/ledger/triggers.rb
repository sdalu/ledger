# frozen_string_literal: true

require "date"

require "ledger/triggers_read"
require "ledger/triggers_record"

module Ledger
    # The trigger of a parked thread (docs/journal.md, section 1): the one
    # event, from a closed list, that says the thread can be taken up
    # again. A trigger is kept as its text in the `tree` row of the piece
    # (`--trigger SPEC`); whether it has fired is derived at every read from
    # the journal, never stored and never written by a hook (TriggersRead),
    # and the outcome rows of its life are written by the commands that
    # first read each stage (TriggersRecord).
    #
    #     Triggers.parse("state P4 verified").text   # => "state P4 verified"
    #     Triggers.read(db, snapshot)["P7"].state    # => :fired
    #
    # The kinds: `state P<n>|O<n> STATE` (that piece or question reaches
    # the state; `state LEDGER:P<n> STATE` one of another ledger, LEDGER
    # its address or `L<id>`), `ledger LEDGER closed` (that other ledger
    # closes), `peer SESSION` (that session writes in the ledger),
    # `session PLACE` (a session is seen in that place), `commit` (a
    # commit is recorded on a piece) and `date YYYY-MM-DD`. The user's own
    # word ("when you say push") is no trigger: the thread waits on the
    # user (`piece --awaits`), and the parse says so.
    module Triggers
        # The pieces' statuses, and the one state a question reaches.
        PIECE_STATES = %w[planned out back blocked verified kept deferred
                          dropped obsolete].freeze
        QUESTION_STATES = %w[answered].freeze
        LIST = "state [LEDGER:]P<n>|O<n> STATE, ledger LEDGER closed, " \
               "peer SESSION, session PLACE, commit, date YYYY-MM-DD"
        # Wordings of the user's own word, which is not a trigger.
        WORD = /\b(say|says|said|tell|tells|told|ok|okay|approve[sd]?|
                  approval|go[ -]ahead|green[ -]light|your\sword|my\sword|
                  confirm\w*|agree\w*)\b/ix
        # Another ledger: `L<id>` or the address of its file.
        OTHER = %r{L[1-9]\d*|/\S*LEDGER(?:-[^/\s:]+)?\.md}
        REF = /\A(?<ref>(?:#{OTHER}:)?[PO][1-9]\d*) (?<state>[a-z]+)\z/
        LEDGER = /\A(?<ledger>#{OTHER}) closed\z/
        PEER = /\A[\w.:-]+\z/
        PLACE = %r{\A/\S.*\z}
        DAY = /\A\d{4}-\d{2}-\d{2}\z/

        # The kinds, each with the method that reads what follows it.
        KINDS = { "state" => :state, "ledger" => :ledger, "peer" => :peer,
                  "session" => :place, "commit" => :commit,
                  "date" => :date }.freeze

        # One trigger: its KIND and the ARGS that follow it.
        Spec = Data.define(:kind, :args) do
            def text = [kind, *args].join(" ")
        end

        module_function

        # The Spec TEXT says; Refused for any other text, with the list.
        def parse(text)
            kind, rest = text.to_s.strip.split(/\s+/, 2)
            parser = KINDS[kind]
            spec = send(parser, rest.to_s) if parser
            spec || refuse(text)
        end

        def read(...) = Reader.new(...).call

        # `1 trigger fired: P7` for the ENTRIES fired and not yet picked or
        # folded (the status line's clause); nil when there are none.
        def clause(entries)
            ids = entries.values.select { it.state == :fired }.map(&:id)
            return if ids.empty?

            "#{ids.size} trigger#{"s" unless ids.size == 1} fired: " \
                "#{ids.join(", ")}"
        end

        def record(...) = Recorder.call(...)

        # The words an outcome row of the trigger TEXT carries, armed at
        # AT ms.
        def detail(text, at)
            "#{text}, armed #{Time.at(at / 1000).strftime("%FT%T%:z")}"
        end

        def state(rest)
            match = REF.match(rest) or return
            known = (PIECE_STATES if match[:ref].split(":").last
                                                .start_with?("P")) ||
                    QUESTION_STATES
            Spec.new("state", [match[:ref], match[:state]]) if
                known.include?(match[:state])
        end

        def ledger(rest)
            match = LEDGER.match(rest) or return

            Spec.new("ledger", [match[:ledger], "closed"])
        end

        def commit(rest) = (Spec.new("commit", []) if rest.empty?)

        def peer(rest) = (Spec.new("peer", [rest]) if PEER.match?(rest))

        def place(rest)
            Spec.new("session", [rest.chomp("/")]) if PLACE.match?(rest)
        end

        def date(rest)
            return unless DAY.match?(rest) && Date.valid_date?(*rest.split("-")
                                                                   .map(&:to_i))

            Spec.new("date", [rest])
        end

        def refuse(text)
            if WORD.match?(text.to_s)
                raise Refused, "--trigger #{text.inspect} is your word, not " \
                               "a trigger: the thread waits on you, which " \
                               "`piece --awaits WORD` says (start, commit, " \
                               "deploy, push, merge or other (what))"
            end
            raise Refused, "--trigger #{text.inspect} is not a trigger; " \
                           "one of: #{LIST}"
        end
    end
end
