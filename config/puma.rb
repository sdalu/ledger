# frozen_string_literal: true

# How the viewer is served: one process, threads enough for the open
# event streams (one each) and the requests beside them, the
# addresses the local file names. Nothing under lib/ knows it.

require "fileutils"

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "ledger_viewer"
require "ledger_viewer/listeners"

settings = LedgerViewer::Config.load(root: File.expand_path("..", __dir__))

# So rake server:stop and server:restart find this process rather than
# guess at one from a command line. Relative to the checkout, which the
# launcher makes the working directory.
FileUtils.mkdir_p("tmp")
pidfile "tmp/puma.pid"

workers 0
threads 0, LedgerViewer::THREADS

# An address this host cannot bind now (another network, an interface
# gone) is left out and said, rather than refusing every listener; none
# left is an error (LedgerViewer::Listeners).
kept, dropped = LedgerViewer::Listeners.served(settings)
dropped.each do |address|
    warn "ledger-viewer: #{address} not assignable here (EADDRNOTAVAIL), " \
         "not served"
end
kept.each { bind it }

# A request here is short: a restart waits for what is in flight, and no
# longer than this for one that hangs.
force_shutdown_after 30

before_restart { warn "ledger-viewer: restarting" }
