# frozen_string_literal: true

module Ledger
    # The significant words of a text, for comparing two of them: folded to
    # lower case without accents, cut at anything that is no letter or
    # digit, a trailing plural `s` dropped, and the words every sentence
    # holds (English and French stop words) and those under three letters
    # left out.
    #
    #     ThreadWords.of("Les tests du viewer")   # => Set["test", "viewer"]
    module ThreadWords
        MIN = 3
        STOP = %w[
            the and for with from that this these those are was were been
            has have had not but you your its our their they them she him
            her his who whom what which when where why how can could will
            would shall should may might must does did done doing into onto
            out off over under than then there here also just only any all
            some such very more most other each about after before again
            because while still too yet let get got make made need needs
            want please now one new use used using like
            les des une est sont qui que quoi dont leur leurs ses son sa
            mon ton nos vos aux par pour sur sous dans avec sans chez
            vers entre ils elles nous vous cet cette ces mais donc car
            comme aussi tout tous toute toutes plus moins tres bien
            fait faire faut faudrait peut peux veux voudrais dois doit
            avoir etre avait ete sera serait ont suis sommes
            puis encore alors ainsi deux voir mets mettre
        ].to_set.freeze

        module_function

        # The set of significant words of TEXT.
        def of(text)
            fold(text).scan(/[[:alnum:]]+/).filter_map { word(it) }.to_set
        end

        def fold(text)
            text.to_s.unicode_normalize(:nfd).gsub(/\p{M}/, "").downcase
        end

        def word(token)
            return if token.length < MIN || STOP.include?(token)

            token.length > MIN && token.end_with?("s") ? token.chop : token
        end
    end
end
