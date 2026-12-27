# frozen_string_literal: true

require "ledger/inbox_action"

require_relative "say"
require_relative "say_tree_rules"

module LedgerViewer
    # The user's tree actions on a thread: re-parent, park, merge,
    # not-a-thread, open-here, done-and-back and supersede, each an entry
    # holding `action`, `item` and the action's fields (Ledger::
    # InboxAction) and no `ref`; the Revoke of the standing grant names
    # no item. A form that names an `action` is read by
    # this class instead of Say. Checked against the ledger as it stands,
    # as every send is (SayTreeRules); the page never changes an item, a
    # session files the entry with the command it is listed with. Every
    # refusal is a 409 and nothing is written.
    class SayTree < Say
        include SayTreeRules

        ACTIONS = Ledger::InboxAction::KINDS

        # The one entry the form makes, as a one-element list.
        def one
            fields = { "ref" => nil }
            action(fields)
            too_long!(fields)
            [Body.new(fields:, text: @text, anchor: "inbox")]
        end

        private

        # The fields an action entry holds: the action and its item, its
        # own fields; checked against the ledger, then in the shape the
        # inbox files.
        def action(fields)
            name = @form["action"]
            kind = ACTIONS[name] or
                refuse(409, "An action is #{ACTIONS.keys.join(", ")}.")
            fields.merge!("action" => name, "item" => @form["item"].strip)
            refuse(409, "Name the item the action is about.") if
                fields["item"].empty? && !kind.items.empty?
            own_fields(kind, fields)
            check_action(kind, fields)
        end

        def own_fields(kind, fields)
            kind.fields.each_key do |name|
                fields[name] = @form[name].strip
                refuse(409, "#{fields["action"]} needs its #{name}.") if
                    fields[name].empty?
            end
            optional_fields(fields)
        end

        # What an action may carry besides (InboxAction::OPTIONAL), when
        # the form filled it.
        def optional_fields(fields)
            Ledger::InboxAction::OPTIONAL.fetch(fields["action"], {})
                                         .each_key do |name|
                value = @form[name].strip
                fields[name] = value unless value.empty?
            end
        end

        def check_action(kind, fields)
            found(item_of(fields["item"], kind)) unless kind.items.empty?
            rule = :"do_#{fields["action"].tr("-", "_")}"
            send(rule, fields) if respond_to?(rule, true)
            Ledger::InboxAction.check!(fields.merge("text" => @text))
        rescue Ledger::Refused => e
            refuse(409, e.message)
        end
    end
end
