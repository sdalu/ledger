# frozen_string_literal: true

require "socket"

module LedgerViewer
    # The listeners puma binds: those of the config whose address this
    # host can bind now. An address not assignable here (its interface
    # gone, the host on another network) is dropped and named, so the
    # others are still served; any other failure, or no address left, is
    # an error: the viewer never starts with nothing to serve.
    module Listeners
        module_function

        # [the listeners kept, the host:port of each dropped]. PROBE takes
        # a host and binds a throwaway socket on it, port 0: a port this
        # viewer already holds (a restart in place) is no failure.
        def served(config, probe: method(:probe))
            pairs = config.bind.zip(config.listeners)
            dropped = pairs.reject { assignable?(it.first, probe) }
            kept = pairs - dropped
            if kept.empty?
                raise ConfigError, "bind: no address assignable here " \
                                   "(#{config.bind.join(", ")})"
            end

            [kept.map(&:last), dropped.map(&:first)]
        end

        def assignable?(address, probe)
            probe.call(address.rpartition(":").first
                              .delete_prefix("[").delete_suffix("]"))
            true
        rescue Errno::EADDRNOTAVAIL
            false
        end

        def probe(host) = TCPServer.new(host, 0).close
    end
end
