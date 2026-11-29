# frozen_string_literal: true

module Ledger
    module Commands
        # `piece --commits SHA[,SHA...]`: the commits that landed a piece,
        # appended to the ones it holds, never replacing them. An id is 7 to
        # 40 hex digits, kept lower-case; one already held, or repeated in
        # the list, is ignored. `--uncommits SHA[,SHA...]` takes commits off
        # the piece again, each id as held (a piece that holds none has its
        # commit word unspent again). Resolved inside the write, so a
        # refusal leaves nothing written.
        class PieceCommits
            SHA = /\A\h{7,40}\z/

            def initialize(change, db, opts)
                @change = change
                @db = db
                @opts = opts
            end

            # Both flags on PIECE (a row id); -> how many commits were
            # added.
            def write(piece)
                refuse_both
                remove(piece)
                append(piece)
            end

            private

            def refuse_both
                return unless @opts.key?("commits") && @opts.key?("uncommits")

                raise Refused, "--commits and --uncommits are one write each"
            end

            def append(piece)
                return 0 unless @opts.key?("commits")

                held = @db[:piece_commits].where(piece_id: piece)
                last = held.max(:position) || -1
                added = listed("commits") - held.select_map(:sha)
                added.each_with_index do |sha, offset|
                    add(piece, sha, last + 1 + offset)
                end
                added.size
            end

            def add(piece, sha, position)
                @change.insert(:piece_commits, piece_id: piece, sha:, position:)
            end

            # Refused for an id the piece does not hold.
            def remove(piece)
                return unless @opts.key?("uncommits")

                rows = @db[:piece_commits].where(piece_id: piece).all
                listed("uncommits").each do |sha|
                    row = rows.find { it[:sha] == sha } or
                        raise Refused, "--uncommits #{sha}: not held by " \
                                       "the piece"
                    @change.delete(:piece_commits, row[:id])
                end
            end

            # The ids of FLAG, lower-cased, each once, in order.
            def listed(flag)
                ids = @opts[flag].split(/[,\s]+/).reject(&:empty?)
                raise Refused, "--#{flag} takes SHA[,SHA...]" if ids.empty?

                ids.each do |id|
                    next if SHA.match?(id)

                    raise Refused, "--#{flag} #{id}: 7 to 40 hex digits"
                end
                ids.map(&:downcase).uniq
            end
        end
    end
end
