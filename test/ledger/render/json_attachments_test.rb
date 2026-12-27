# frozen_string_literal: true

require_relative "json_test"

# What each piece and question carries to look at, counted by kind in the
# export's `attachments`: pictures by the file a name opens on, a piece's
# staged diff, and nothing for an item with none.
class JsonAttachmentsTest < JsonCase
    NONE = { picture: 0, page: 0, figure: 0, diff: 0 }.freeze
    # [piece, role, name]: P1 a before image, an after page and a text
    # figure; P2 a before image only; P3 nothing.
    SIDES = [[1, "before", "shot.png"], [1, "after", "home.html"],
             [1, "after", "table.txt"], [2, "before", "shot.png"]].freeze
    # O1: two images, a directory with one page, a name gone from the
    # journal; O2 nothing.
    NAMED = %w[a.svg b.webp site gone.png].freeze

    def rows(change)
        goal(change)
        3.times { piece(change) }
        2.times { question(change) }
        attach_pieces(change)
        attach_questions(change)
    end

    def attach_pieces(change)
        %w[shot.png home.html table.txt].each { place(change, it) }
        SIDES.each_with_index do |(piece, role, name), at|
            change.insert(:piece_pictures, piece_id: piece, position: at,
                                           role:, name:)
        end
        change.insert(:piece_diffs, piece_id: 1, event_id: change.event_id,
                                    tree: "a" * 40, repo: "r", diff: "+x",
                                    size: 2)
    end

    def attach_questions(change)
        place(change, "a.svg")
        place(change, "b.webp")
        place(change, "index.html", name: "site", path: "index.html")
        NAMED.each_with_index do |name, at|
            change.insert(:question_pictures, question_id: 1, position: at,
                                              name:)
        end
        # a picture still being drawn counts for none
        change.insert(:question_pictures, question_id: 1, position: 4,
                                          pending_id: 3)
    end

    def place(change, file, name: file, path: "")
        type = Ledger::Pictures::TYPES.fetch(File.extname(file))
        change.insert(:pictures, name:, path:, type:,
                                 sha256: Ledger::Pictures.blob(db, file))
    end

    def counts(kind, at) = document[kind][at][:attachments]

    def test_a_piece_counts_its_pictures_by_kind_and_its_diff
        build

        assert_equal({ picture: 1, page: 1, figure: 1, diff: 1 },
                     counts(:pieces, 0))
        assert_equal NONE.merge(picture: 1), counts(:pieces, 1)
    end

    def test_a_question_counts_the_pictures_placed_on_it
        build

        assert_equal NONE.merge(picture: 2, page: 1), counts(:questions, 0)
    end

    def test_an_item_without_attachments_counts_zero_for_every_kind
        build

        assert_equal NONE, counts(:pieces, 2)
        assert_equal NONE, counts(:questions, 1)
    end

    def test_the_counts_come_after_the_pictures_in_the_object
        build
        piece = document[:pieces].first.keys

        assert_equal :picture_pending, piece[piece.index(:attachments) - 1]
    end
end
