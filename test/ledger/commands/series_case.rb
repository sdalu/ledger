# frozen_string_literal: true

require_relative "../../support/green_gate"
require_relative "diff_case"

# What the series word tests share: the ledger of DiffCase at the top of a
# scratch git repository, with pieces P1 to P3 verified, the series filed
# by `word --series`, and the helpers that stage a file and turn the
# gate green for the tree staged.
class SeriesCase < DiffCase
    include GreenGate

    DATE = ["--date", "2026-11-20"].freeze

    def setup
        super
        2.times do |n|
            ok("piece", @path, *NEW, *ROUTE, *CASE, "--no-picture", "w",
               "--status", "verified", "--verified-by", "me",
               "--evidence", "green #{n}")
        end
    end

    def series(pieces, words = "commit", *)
        ok("word", @path, "--series", pieces, "--word", words, *DATE, *)
    end

    # The gate green for the tree now staged.
    def stamp = green_gate

    def await(id = "P1") = ok("piece", @path, id, "--awaits", "commit")

    # The ledger at @path as a snapshot.
    def own
        id = db[:ledgers].where(place: @repo).get(:id)
        Ledger::Snapshot.read(db, id)
    end

    # Everything a refusal must leave alone, the series' ledger too; a
    # refusal's own outcome row apart.
    def state = [super, totals.except(:outcomes)]

    def decisions = db[:decisions].order(:n).select_map(:body)

    def rows
        db[:series_words].order(:id).select_map(%i[piece_id words decision_id])
    end

    def outcomes
        db[:outcomes].where(kind: "threads")
                     .where(Sequel.like(:rule, "words.%")).order(:id)
                     .select_map(%i[rule ref detail])
    end
end
