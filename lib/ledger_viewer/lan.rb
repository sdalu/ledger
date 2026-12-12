# frozen_string_literal: true

require "sesam"

module LedgerViewer
    # The lan setting, the networks whose callers need no sign-in, and
    # the proxies setting, read the same way.
    module Lan
        # `given` as sesam reads networks (192.0.2.0/24, ::1/128, one
        # address); one that does not parse is refused at boot, not at
        # the first request.
        def self.networks(given, name = "lan")
            Sesam::Networks.new(given, name).to_a
        rescue Sesam::Networks::Error => e
            raise ConfigError, e.message
        end
    end
end
