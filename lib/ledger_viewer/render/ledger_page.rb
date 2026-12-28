# frozen_string_literal: true

require_relative "blocks"
require_relative "case"
require_relative "item_code"
require_relative "kit"
require_relative "lead"
require_relative "raid"
require_relative "ties"
require_relative "ledger_record"
require_relative "mockups"
require_relative "reading"
require_relative "refs"
require_relative "say_form"
require_relative "waker"
require_relative "word_form"

module LedgerViewer
    module Render
        # What a live ledger's page keeps of the old ledger page: the kit
        # of builders that draw its Record tab and the pictures of its
        # pane (LedgerRecord), and the read-only page of a closed ledger
        # (ClosedPage), which is the old page without any part that writes.
        class LedgerPage
            include LedgerRecord

            NOTE = "A note to the session working on this ledger"

            # ledgers: where a picture's bytes are read; config: whose
            # session secret signs the keys to a ledger's pictures.
            def initialize(scope, page, ledgers, config)
                @scope = scope
                @page = page
                @ledgers = ledgers
                @config = config
            end

            # The read-only page of the closed ledger `closed` (a
            # Ledgers::Closed).
            def read_only(closed)
                ClosedPage.new(@scope, @page, @ledgers, @config, closed)
            end

            # The Mockups that draw the pictures of the ledger `entry`,
            # read as `reading`, under `scope`: the Record's and the pane's.
            def mockups(scope, entry, reading)
                Mockups.new(scope, files_path(entry.id), reading, bytes(entry))
            end

            private

            # Whether the page has no pane for a code to open an item in.
            def inert? = false

            # The waker's part of the head: [its switch, its keywords].
            def waker(kit, entry, token)
                waking = @ledgers.waker(entry)
                switch = Waker.new(kit.scope, kit.lid, token)
                unread = switch.unread(waking, kit.reading.unread)
                [switch.html(waking), { on: waking.on, unread: }]
            end

            def note(kit)
                kit.say.html(SayForm::BLANK.with(label: NOTE))
            end

            # `states`: {id => state} of the items the tree holds, which
            # colour their codes.
            def kit(entry, reading, token, states = {})
                scope = @scope.page(titles(reading), states:, inert: inert?)
                cases = Case.new(scope)
                lid = entry.id
                Kit.new(scope:, reading:, lid:, cases:,
                        **Kit.readers(scope, reading),
                        **forms(scope, lid, token, cases),
                        refs: Refs.new(scope), blocks: Blocks.new(scope),
                        mockups: mockups(scope, entry, reading))
            end

            # The builders of the page's forms: answers and words.
            def forms(scope, lid, token, cases)
                { say: SayForm.new(scope, lid, token, cases),
                  word: WordForm.new(scope, lid, token) }
            end

            # The bytes of a picture of one file, by its name.
            def bytes(entry)
                lambda do |name|
                    @ledgers.picture(entry, name, "").fetch(:bytes).to_s
                end
            end

            # What an id stands for, so that a link to it can say; a
            # record's (X, F, C, N, D) by its line.
            def titles(reading)
                titled = (reading.pieces + reading.questions +
                          reading.closed_questions)
                         .to_h { [it["id"], it["title"]] }
                reading.criteria.each do |criterion|
                    title, = Text.title_of(criterion["text"])
                    titled[criterion["id"]] = title
                end
                records(reading, titled)
            end

            def records(reading, titled)
                reading.refs.each do |id, ref|
                    next if titled.key?(id) || !ItemCode.record?(id)

                    line = ref["line"].to_s.sub(/\A- /, "")
                    titled[id] = Text.shorten(line, 80)
                end
                titled
            end
        end
    end
end
