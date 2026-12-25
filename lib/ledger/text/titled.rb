# frozen_string_literal: true

require "ledger/text/codes"
require "ledger/text/title"
require "ledger/tree"

module Ledger
    module Text
        # K1 of the threads design, never bare: a code of an item of a
        # ledger (G P O U Z, and D X F for criteria, decisions and facts)
        # in a reply carries the item's title in the same sentence, or in
        # brackets right after the code. Pure: strings and titles in, the
        # codes found bare out.
        #
        #     Titled.bare("P5 is out", ledgers)               # => [Bare(P5)]
        #     Titled.bare("P5 (bench pairs) is out", ledgers) # => []
        #
        # What counts as the title: the whole of it, its first three
        # words (how a viewer cuts it short), or any four consecutive
        # words of it (a reworded head with the tail kept). One or two
        # words alone are too common to prove the title was meant. A
        # code in a code span or a fenced block is not read, as a path
        # or a name is not (Codes::CODE); a title inside a span still
        # counts. An inbox entry (N) has no title and is never demanded.
        module Titled
            LETTERS = %w[G P O U Z D X F].freeze
            TOKEN = /\A[A-Z][0-9]+\z/
            FENCE = /^[ \t]*(`{3,}|~{3,})[^\n]*\n.*?
                     (?:^[ \t]*\1[`~]*[ \t]*$|\z)/mx
            SPAN = /(`+)[^`]+?\1/
            # A bracket right after a code, kept on one line.
            AFTER = /\A[ \t]*[(\[][^)\]\n]{1,200}[)\]]/
            BREAK = /\n|[.!?](?=\s|\z)/
            RUN = 4
            HEAD = 3
            # Letter => [table, column] of the items titled by their text.
            STANDING = { "D" => %i[criteria text], "X" => %i[decisions body],
                         "F" => %i[facts text] }.freeze

            # One code found bare, on the ledger at ADDRESS (LEDGER_ID)
            # holding it, whose item has TITLE.
            Bare = Data.define(:code, :address, :ledger_id, :title)

            module_function

            # {id => title} of the items of SNAPSHOT that have one.
            def titles(snapshot)
                found = Tree.titles(snapshot).merge(standing(snapshot))
                found.reject { |_, title| title.to_s.strip.empty? }
            end

            # The criteria, decisions and facts, titled by the head of
            # their text.
            def standing(snapshot)
                STANDING.each_with_object({}) do |(letter, columns), out|
                    table, column = columns
                    snapshot[table].each do |row|
                        out["#{letter}#{row[:n]}"] =
                            Title.split(row[column].to_s).first
                    end
                end
            end

            # [Bare] of the codes of TEXT that name an item of one of
            # LEDGERS ([[address, ledger_id, {id => title}]]) and stand
            # somewhere without its title: one per code and ledger.
            def bare(text, ledgers)
                occurrences(text).flat_map do |code, contexts|
                    missing(code, contexts, ledgers)
                end
            end

            # The ledgers holding CODE, when one of its CONTEXTS carries
            # the title of none of them.
            def missing(code, contexts, ledgers)
                held = ledgers.filter_map do |address, id, titles|
                    [address, id, titles[code]] if titles[code]
                end
                return [] if contexts.all? do |context|
                    held.any? { |*, title| titled?(title, context) }
                end

                held.map { |*where, title| Bare.new(code, *where, title) }
            end

            # {code => [context of each occurrence]} outside spans.
            def occurrences(text)
                seen = Hash.new { |all, code| all[code] = [] }
                mask(text.to_s).to_enum(:scan, Codes::CODE).each do
                    found = Regexp.last_match
                    next unless item?(found[0])

                    seen[found[0]] << context(text, *found.offset(0))
                end
                seen
            end

            def item?(code)
                TOKEN.match?(code) && LETTERS.include?(code[0])
            end

            # TEXT with its fenced blocks and code spans blanked, offsets
            # kept.
            def mask(text)
                blank = ->(found) { found.gsub(/[^\n]/, " ") }
                text.gsub(FENCE, &blank).gsub(SPAN, &blank)
            end

            # The sentence around [FROM, UPTO) of TEXT and the bracket
            # right after it.
            def context(text, from, upto)
                head = text[0...from]
                start = [(head.rindex("\n") || -1) + 1,
                         (head.rindex(/[.!?]\s/) || -2) + 2].max
                stop = text.index(BREAK, upto) || text.length
                "#{text[start...stop]} #{text[upto..][AFTER]}"
            end

            # Whether TITLE's words stand in CONTEXT, as the module says.
            def titled?(title, context)
                have = " #{words(context).join(" ")} "
                need = words(title)
                return true if need.empty?

                parts = [need, need.first(HEAD), *need.each_cons(RUN)]
                parts.any? { have.include?(" #{it.join(" ")} ") }
            end

            def words(text) = text.to_s.downcase(:fold).scan(/[\p{L}\p{N}]+/)
        end
    end
end
