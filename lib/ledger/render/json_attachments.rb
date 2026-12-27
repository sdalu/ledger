# frozen_string_literal: true

require "ledger/pictures"

module Ledger
    module Render
        class Json
            # What each piece and question carries to look at, counted by
            # kind: `picture` (an image or screenshot), `page` (an HTML
            # mockup), `figure` (a text figure) and `diff` (the staged
            # diff captured for a piece's commit word). A picture counts
            # by the file its name opens on, as the viewer draws it; a
            # name that opens on nothing, or is gone, counts for none.
            class Attachments
                def initialize(snapshot)
                    @kinds = kinds(snapshot.pictures)
                    @diffs = snapshot.piece_diffs.to_set { it[:piece_id] }
                end

                # The counts of PIECE, whose pictures are NAMES.
                def piece(piece, names)
                    counts(names, diff: @diffs.include?(piece[:id]))
                end

                # The counts of a question whose pictures are NAMES.
                def question(names) = counts(names, diff: false)

                private

                def counts(names, diff:)
                    found = names.filter_map { @kinds[it] }.tally
                    { picture: found[:picture].to_i, page: found[:page].to_i,
                      figure: found[:figure].to_i, diff: diff ? 1 : 0 }
                end

                # {name => its kind}, nil for a name that opens on nothing.
                def kinds(rows)
                    rows.group_by { it[:name] }.to_h do |name, files|
                        [name, kind(opens(name, files))]
                    end
                end

                # The file a name opens on, as the viewer picks it.
                def opens(name, files)
                    return name if files.one? && files.first[:path].empty?

                    Pictures.pick(files.map { it[:path] })
                end

                def kind(file)
                    return unless file

                    extension = File.extname(file).downcase
                    if Pictures::CLASSES[1].include?(extension) then :picture
                    elsif extension == ".txt" then :figure
                    else :page
                    end
                end
            end
        end
    end
end
