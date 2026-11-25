# frozen_string_literal: true

require "json"

require_relative "helper"

# The base of the tests of lines that end: BETA with a piece P1, and the
# document its JSON gives.
class ExpiryCase < CommandCase
    SHA = "a1b2c3d"
    FORM = "--until takes P<n>:commit or P<n>:verified"

    def setup
        super
        ok("piece", BETA, "new", "--title", "Try the sort", "--route",
           "sonnet, effort: low", "--problem", "p", "--risk", "2/10 — r",
           "--no-picture", "w")
    end

    def doc = JSON.parse(ok("show", BETA, "--json"))

    def facts = doc["facts"].map { it["id"] }

    def noticed_id = db[:noticed].order(:id).get(:id)

    def commit = ok("piece", BETA, "P1", "--commits", SHA)

    def verify
        ok("piece", BETA, "P1", "--status", "verified", "--verified-by", "me",
           "--evidence", "suite green")
    end
end
