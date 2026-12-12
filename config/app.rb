# -*- ruby -*-
# frozen_string_literal: true

# What is true of the program wherever it runs. Plain Ruby ending in a
# Hash; ~/.config/ledger-viewer/app.local.rb is read second and wins on
# any key. The ledgers and sesam's users are in the journal,
# $LEDGER_JOURNAL or ~/.local/state/orchestration/journal.db.

{
    # Where puma listens, and so the names the Host header may carry.
    bind: "tcp://127.0.0.1:4590",

    # Networks whose callers need no sign-in (each as 192.0.2.0/24 or
    # one address): none, so that everyone signs in. A caller there reads
    # the pages and sends answers; the form's token, Origin and same-site
    # checks still apply to it.
    lan: [],

    # The path the viewer is served under ("" for the root, or /name),
    # for a proxy that passes that path through; every page's links
    # carry it.
    prefix: "",

    # The proxies trusted to name the caller in their Forwarded header
    # (as lan is written). A proxy NOT named here is the caller: one
    # inside lan would admit everyone it forwards without a sign-in.
    proxies: [],

    # What the browser's address bar says when the viewer is reached
    # through a proxy (https://HOST): the one origin, besides the
    # viewer's own, a form may be posted from. nil, none.
    origin: nil,

    # Where rake tls leaves the certificate and key: outside the
    # checkout, which is pushed.
    tls_dir: "~/.config/ledger-viewer/tls",

    # How long a browser stays signed in, in days.
    session_days: 30
}
