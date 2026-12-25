# frozen_string_literal: true

require "ledger/carried"

module Ledger
    module Carried
        # A carried word is addressed: the user's message names the
        # ledger (`Ledger`, or the repository it sits in), each piece and
        # each word, as in `Ledger: commit P7`. A bare `commit P7`, which
        # any session might take for its own, is refused.
        module Addressing
            module_function

            # Refusal unless TEXT names what TARGET files.
            def check!(text, target)
                missing = []
                missing << "the ledger (#{target.names.join(" or ")})" unless
                    mentions?(text, target.names)
                missing += target.refs.reject { mentions?(text, [it]) }
                missing += target.words.reject { mentions?(text, [it]) }
                return if missing.empty?

                raise Refusal.new(:addressed, "the word does not name " \
                                              "#{missing.join(", ")}")
            end

            def mentions?(text, patterns)
                names = patterns.map { Regexp.escape(it) }.join("|")
                text.match?(/(?<!\w)(?:#{names})(?!\w)/i)
            end
        end
    end
end
