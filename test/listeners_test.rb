# frozen_string_literal: true

require "test_helper"
require "ledger_viewer/listeners"

# The listeners served: an address this host cannot bind is dropped and
# named, the others kept; none left, or another failure, is an error.
class ListenersTest < Minitest::Test
    LAN = "192.0.2.10:4590"
    LOOP = "127.0.0.1:4590"

    def setup = @dir = Dir.mktmpdir("listeners", SANDBOX)

    def config(bind)
        LedgerViewer::Config.new(root: @dir, bind:, session_days: 1,
                                 session_secret: "s" * 32, tls_dir: "tls")
    end

    # A probe that fails with ERROR for the hosts in GONE.
    def probe(gone, error = Errno::EADDRNOTAVAIL)
        ->(host) { raise error if gone.include?(host) }
    end

    def test_an_address_not_assignable_is_dropped_and_the_others_kept
        kept, dropped = LedgerViewer::Listeners.served(
            config([LAN, LOOP]), probe: probe(%w[192.0.2.10])
        )

        assert_equal ["tcp://#{LOOP}"], kept
        assert_equal [LAN], dropped
    end

    def test_every_address_assignable_keeps_them_all
        kept, dropped = LedgerViewer::Listeners.served(
            config([LAN, LOOP]), probe: probe([])
        )

        assert_equal ["tcp://#{LAN}", "tcp://#{LOOP}"], kept
        assert_empty dropped
    end

    def test_no_address_left_is_an_error
        error = assert_raises(LedgerViewer::ConfigError) do
            LedgerViewer::Listeners.served(
                config([LAN]), probe: probe(%w[192.0.2.10])
            )
        end

        assert_includes error.message, LAN
    end

    def test_another_failure_is_not_taken_for_an_absent_address
        assert_raises(Errno::EACCES) do
            LedgerViewer::Listeners.served(
                config([LAN, LOOP]),
                probe: probe(%w[192.0.2.10], Errno::EACCES)
            )
        end
    end

    def test_the_real_probe_binds_loopback_and_not_an_address_held_by_none
        assert LedgerViewer::Listeners.assignable?(
            LOOP, LedgerViewer::Listeners.method(:probe)
        )
        refute LedgerViewer::Listeners.assignable?(
            LAN, LedgerViewer::Listeners.method(:probe)
        )
    end
end
