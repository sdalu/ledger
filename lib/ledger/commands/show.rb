# frozen_string_literal: true

require "json"

require "ledger/abandon"
require "ledger/commands/show_history"
require "ledger/commands/show_since"
require "ledger/commands/show_tree"
require "ledger/commands/show_relations"

module Ledger
    module Commands
        # `show PATH [ID] [--json]`: the whole ledger as Markdown, or one
        # item as `key: value` lines; either one as JSON v1. PATH is a live
        # ledger's address or `L<id>`, live or closed; a closed one's
        # Markdown ends with the line saying how it closed (Abandon.line).
        # A fact or noticed line that is done or retired is left out of
        # both; `--all` keeps it in the Markdown, marked. A ledger under
        # another, or related to others, names them in a block under the
        # header (`under:`, `related:`). `--json --since WHEN` adds
        # `moved_since`: what moved after WHEN (MovedSince).
        class Show < CLI::Command
            include ShowHistory
            include ShowTree
            include ShowSince

            USAGE = "PATH [ID]"
            LEDGER = /\AL([1-9]\d*)\z/
            SUMMARY = "the whole ledger as Markdown, or one item's fields " \
                      "and links; --all keeps the facts and noticed lines " \
                      "that are done or retired"
            # The lists of the JSON document an id's letter is looked up in.
            LISTS = { "P" => %i[pieces], "O" => %i[questions closed_questions],
                      "D" => %i[criteria], "C" => %i[constraints],
                      "F" => %i[facts], "X" => %i[decisions],
                      "G" => %i[goals], "U" => %i[asks] }.freeze
            UNKNOWN = "is no piece, question, criterion, fact, " \
                      "constraint, decision, goal, ask or noticed line of"

            private

            def flags(parser)
                parser.on("--json", "JSON v1") { @opts[:json] = true }
                parser.on("--all", "the Markdown with the done and retired " \
                                   "facts and noticed lines, marked") do
                    @opts[:all] = true
                end
            end

            def run(path, ref = nil)
                refuse_flags(ref)
                id = row(path)[:id]
                snapshot = Snapshot.read(journal.db, id)
                return ledger(id, snapshot) unless ref

                item = item(id, snapshot, ref) or
                    refuse("#{ref} #{UNKNOWN} #{path}")
                @out.puts @opts[:json] ? json(item) : text(item)
                0
            end

            # The ledger row PATH names: an address, or L<id>.
            def row(path)
                match = LEDGER.match(path) or return journal.ledger(path)

                journal.ledger_by_id(match[1].to_i)
            end

            def ledger(id, snapshot)
                if @opts[:json]
                    @out.puts ledger_json(id)
                else
                    @out.print markdown(snapshot)
                    closed = Abandon.line(journal.db, snapshot.ledger)
                    @out.puts "\n#{closed}" if closed
                end
                0
            end

            def markdown(snapshot)
                spent = Series.spent(journal.db, snapshot.ledger_id)
                Render::Markdown.render(snapshot, ids: true, all: @opts[:all],
                                                  spent:)
            end

            def item(id, snapshot, ref)
                if ref.start_with?("Z")
                    return with_tree(noticed(snapshot, ref), snapshot, ref)
                end

                lists = LISTS.fetch(ref[0], [])
                doc = Read.ledger(journal, id)
                found = doc.values_at(*lists).flatten.find { it[:id] == ref }
                found ||= out_of_list(snapshot, ref)
                with_tree(found && with_links(found, doc[:links], ref),
                          snapshot, ref)
            end

            # A fact done or retired is not in the document's list; its
            # item is still asked for by id.
            def out_of_list(snapshot, ref)
                row = snapshot.facts.find { "F#{it[:n]}" == ref }
                return unless row

                { id: ref, **row.slice(:text, :pointer),
                  **Expiry.state(snapshot, row) }
            end

            # A noticed line has the id of its row, nowhere else printed.
            def noticed(snapshot, ref)
                row = snapshot.noticed.find { "Z#{it[:id]}" == ref }
                return unless row

                { id: ref, line: row[:line], **Expiry.state(snapshot, row) }
            end

            def with_links(item, links, ref)
                mine = links.select { it[:from] == ref }.group_by { it[:kind] }
                return item if mine.empty?

                targets = mine.transform_values { |list| list.map { it[:to] } }
                item.merge(links: targets)
            end

            def json(item)
                JSON.generate(schema: Render::Json::SCHEMA, kind: "item", item:)
            end

            # Scalars as `key: value`, lists joined by ` | `, a link kind
            # as its own line (`rests-on: F2, C3`), then a piece's history
            # (ShowHistory) and its place in the tree (ShowTree).
            def text(item)
                links = item[:links] || {}
                scalars = item.except(:links, :tree, *ShowHistory::KEYS)
                [*scalars.map { |key, value| "#{key}: #{value(value)}" },
                 *links.map do |kind, ids|
                     "#{kind.tr("_", "-")}: #{ids.join(", ")}"
                 end,
                 *tree_lines(item), *history(item)].join("\n")
            end

            def value(value)
                case value
                when Array then value.map { value(it) }.join(" | ")
                when Hash then value.map do |key, inner|
                    "#{key}=#{value(inner)}"
                end.join(", ")
                else value.to_s
                end
            end
        end
    end
end
