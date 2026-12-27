# frozen_string_literal: true

require "ledger/triggers"

module Ledger
    # The tree actions the viewer sends through the inbox (docs/journal.md,
    # section 4): an entry whose payload holds `action` and `item`, the
    # fields of the action and, for some, a `text`. Its `ref` is empty, so
    # no card of the page takes it for an answer. The session files each
    # with one command, `--take N<n>` among its flags, which checks that
    # the entry it takes asked for what it does (InboxAction.match?);
    # InboxActionShow prints them.
    #
    #     InboxAction.check!("action" => "merge", "item" => "P3",
    #                        "into" => "P5", "text" => "")
    module InboxAction
        PARENT = /\A[GPO][1-9]\d*\z/
        # A new parent: a thread, or `none`, which takes the parent off.
        NEW_PARENT = /\A(?:[GPO][1-9]\d*|none)\z/
        # What an action may carry besides: a one-line next step and return
        # point of the thread an open-here opens.
        LINE = /\A[^\r\n]*\z/
        OPTIONAL = { "open-here" => { "next" => LINE, "return" => LINE } }
                   .freeze
        THREAD = /\A[PO][1-9]\d*\z/
        ASK = /\AU[1-9]\d*\z/
        ITEM = /\A([GPOUZ])[1-9]\d*\z/
        ONE_LINE = /[\r\n]/

        # One action: the letters of the item it is about, the other fields
        # it holds with the pattern each value fits (a trigger's is its
        # own parse), what its `text` is (:title, :why, :reason, :why?,
        # :note or nil for none; :title, :why and :reason are required),
        # and the words that head it in `ledger inbox`.
        Kind = Data.define(:items, :fields, :text, :verb)

        KINDS = {
            "re-parent" => Kind.new(%w[G P O Z], { "parent" => NEW_PARENT },
                                    nil,
                                    "re-parent %<item>s under %<parent>s"),
            "park" => Kind.new(%w[P], { "trigger" => :trigger }, :why?,
                               "park %<item>s until %<trigger>s"),
            "merge" => Kind.new(%w[P O], { "into" => THREAD }, nil,
                                "merge %<item>s into %<into>s"),
            "not-a-thread" => Kind.new(%w[P Z], {}, :why,
                                       "%<item>s is not a thread"),
            "open-here" => Kind.new(%w[G P O], {}, :title,
                                    "open a thread under %<item>s"),
            "done-and-back" => Kind.new(%w[P], {}, nil,
                                        "%<item>s is done: back to its " \
                                        "parent"),
            "supersede" => Kind.new(%w[U], { "by" => ASK }, nil,
                                    "%<item>s is superseded by %<by>s"),
            "open" => Kind.new(%w[Z], {}, :note,
                               "open %<item>s as a piece or a question"),
            "keep" => Kind.new(%w[Z], {}, :reason,
                               "keep %<item>s noticed"),
            "acted-on" => Kind.new(%w[U], {}, nil,
                                   "%<item>s was acted on"),
            "revoke" => Kind.new([], {}, nil, "revoke the standing grant")
        }.freeze
        # The kinds that are about an item (the ledger's own have none).
        ON_ITEMS = KINDS.reject { |_, kind| kind.items.empty? }.freeze
        # Every field an action may hold, whichever it is.
        FIELDS = [*KINDS.values.flat_map { it.fields.keys },
                  *OPTIONAL.values.flat_map(&:keys)].uniq.freeze
        # What a text is called in a refusal.
        TEXTS = { title: "the title of the new thread",
                  why: "why it is no thread", why?: "why it is parked",
                  reason: "why it is kept",
                  note: "the note on the line" }.freeze
        # The texts an action cannot be sent without.
        REQUIRED = %i[title why reason].freeze

        module_function

        # Whether ENTRY (a payload's Hash) is an action.
        def action?(entry) = entry.key?("action")

        # Refused unless FIELDS is a well-formed action entry.
        def check!(fields)
            kind = KINDS[fields["action"]]
            unless kind
                raise Refused, "action is #{KINDS.keys.join(", ")}, not " \
                               "#{fields["action"].inspect}"
            end
            item_ok!(kind, fields["item"])
            own_fields!(kind, fields)
            text_ok!(kind, fields["text"].to_s)
        end

        # An action on the ledger as a whole (no letters) names no item.
        def item_ok!(kind, item)
            return if kind.items.include?(ITEM.match(item.to_s)&.[](1))
            return if kind.items.empty? && item.to_s.empty?

            names = kind.items.map { "#{it}<n>" }.join(", ")
            names = "none, it is about the ledger" if names.empty?
            raise Refused, "item is #{names}, not #{item.inspect}"
        end

        def own_fields!(kind, fields)
            extra = OPTIONAL.fetch(fields["action"], {})
            strays!(fields, kind.fields.keys + extra.keys)
            kind.fields.each { |name, rule| value!(name, rule, fields[name]) }
            extra.each do |name, rule|
                value!(name, rule, fields[name]) if fields.key?(name)
            end
        end

        # Refused when FIELDS holds a field the action does not have.
        def strays!(fields, own)
            stray = (FIELDS - own).find { fields.key?(it) }
            return unless stray

            raise Refused, "#{stray} is not a field of #{fields["action"]}"
        end

        def value!(name, rule, value)
            ok = rule == :trigger ? trigger?(value) : rule.match?(value.to_s)
            return if ok

            raise Refused, "#{name} is missing or wrong: #{value.inspect}"
        end

        def trigger?(value)
            Triggers.parse(value)
            true
        rescue Refused
            false
        end

        def text_ok!(kind, text)
            what = TEXTS[kind.text]
            raise Refused, "an action of this kind has no text" if
                kind.text.nil? && !text.empty?
            raise Refused, "needs #{what}" if
                REQUIRED.include?(kind.text) && text.strip.empty?
            raise Refused, "#{what} is one line" if text.match?(ONE_LINE)
        end

        # Whether the payload of an entry asks for what a command does:
        # ACTION on ITEM with FIELDS (name => value).
        def match?(payload, action, item, fields = {})
            payload["action"] == action && payload["item"] == item &&
                fields.all? { |name, value| payload[name] == value }
        end
    end
end
