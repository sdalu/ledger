# frozen_string_literal: true

require "ledger"
require "ledger/inbox"
require "ledger/inbox_withdraw"
require "ledger/threads_events"

require_relative "form"
require_relative "render/next_waiting"
require_relative "render/reading"
require_relative "say"
require_relative "say_tree"
require_relative "tray"

module LedgerViewer
    # A form posted to a ledger, taken in its order: the size, the token,
    # the ledger, the reading of it, the rules of Say, then the entries
    # filed by Ledger::Inbox.append, actor `viewer:<caller>`. The reading,
    # the rules and the append are one write transaction, so the inbox a
    # send checks (what it replaces) is the inbox it is filed into.
    # Returns where the page goes back to, or raises the Refusal.
    class Sender
        MAX_BODY = 64 * 1024

        # What was posted: to ledger `lid`, `route` (say, say-all or
        # say-batch, the tray, withdraw), a `body` of `length` bytes (the
        # Content-Length, -1 when it is no number), `action` the path
        # posted to, `token` the one this
        # session's forms carry, `actor` who sent it (the events row's).
        Post = Data.define(:lid, :route, :body, :length, :action, :token,
                           :actor)

        # What a send filed: the page it goes back to, the ledger entry
        # and the bodies.
        Filed = Data.define(:anchor, :entry, :bodies)

        def initialize(ledgers) = @ledgers = ledgers

        def call(post)
            form = parsed(post)
            marked(@ledgers.journal.transaction { file(form, post) })
        rescue Ledger::Locked
            raise
        rescue Ledger::Refused => e
            refuse(409, "#{e.message}; nothing was sent.")
        end

        # The entry the form names taken back, when no session has taken
        # it (Ledger::InboxWithdraw), its own write; -> where the page goes
        # back to. A refusal says why and removes nothing.
        def withdraw(post)
            form = parsed(post)
            entry = ledger(post.lid)
            Ledger::InboxWithdraw.call(@ledgers.journal, entry.path,
                                       form["entry"], actor: post.actor)
            "/l/#{post.lid}#inbox"
        rescue Ledger::Locked
            raise
        rescue Ledger::Refused => e
            refuse(409, e.message)
        end

        private

        # The posted form, once its size and its token are checked.
        def parsed(post)
            refuse(413, "Empty or too long.") unless
                post.length.between?(1, MAX_BODY)
            Form.parse(post.body).tap { stale!(it, post) }
        end

        def file(form, post)
            entry = ledger(post.lid)
            bodies = bodies(@ledgers.read(entry), form, post.route)
            Ledger::Inbox.append(@ledgers.journal, entry.path,
                                 bodies.map { entry_of(it) },
                                 actor: post.actor)
            card = anchor(entry, post.route, bodies.first)
            Filed.new("/l/#{post.lid}##{card}", entry, bodies)
        end

        # A `page.mark-made` row for each "Mark read" the send filed, once
        # the transaction has committed; -> where the page goes back to.
        def marked(filed)
            filed.bodies.select { it.fields["read"] }.each do |body|
                Ledger::ThreadsEvents.record(
                    mechanism: "page", event: "mark-made", detail: "read",
                    ref: body.fields["ref"], path: @ledgers.journal.path,
                    ledger_id: filed.entry.ledger_id, err: nil
                )
            end
            filed.anchor
        end

        # The hash Inbox.append files: the fields, then the text.
        def entry_of(body) = body.fields.merge("text" => body.text)

        # The card acted on; an answer or a word turns its card into a
        # receipt, so the page moves on to the first card still waiting
        # after it, the one acted on when none does.
        def anchor(entry, route, body)
            return body.anchor unless route == "say" && receipt?(body)

            reading = Render::Reading.new(@ledgers.read(entry))
            first = Render::NextWaiting.after(reading, body.anchor)
            first ? first[0] : body.anchor
        end

        # A comment on a question, or a picture asked, leaves its card as
        # it was.
        def receipt?(body)
            return false if Render::Terms.aside?(body.fields)

            body.anchor.start_with?("q-") ||
                (body.anchor.start_with?("p-") &&
                    !body.fields.fetch("word", "").empty?)
        end

        def bodies(data, form, route)
            case route
            when "say-batch" then Tray.new(data, form).bodies
            when "say-all" then Say.new(data, form).all
            else say(form).new(data, form).one
            end
        end

        # An action on a thread is read by SayTree, every other send by Say.
        def say(form) = form["action"].empty? ? Say : SayTree

        def ledger(lid)
            @ledgers.find(lid) or refuse(404, "No live ledger by that name.")
        end

        def refuse(status, why) = raise(Refusal.new(status, why))

        def stale!(form, post)
            return if Rack::Utils.secure_compare(form["token"], post.token)
            # the tray is kept in the browser: a reload gives the token
            if post.route == "say-batch"
                refuse(403, "The page is from an earlier run of this " \
                            "viewer: reload it; the tray is kept.")
            end

            raise Stale.new(form.fields.except("token", "text"), form["text"],
                            post.action)
        end
    end
end
