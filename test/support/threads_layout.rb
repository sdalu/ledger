# frozen_string_literal: true

require "json"
require "open3"

# What the tests of the threads page's geometry (public/threads_layout.js)
# share: a small tree and the means to run the script under node on it.
module ThreadsLayoutSupport
    LAYOUT = File.expand_path("../../public/threads_layout.js", __dir__)

    # G1 holds P1 (holding P3 and P4) and P2; G2 stands alone. P4 waits on
    # P3 (one column) and P2 on P4 (a column to its right).
    TREE = [
        { id: "G1", parent: nil, children: %w[P1 P2], state: "live",
          title: "the goal" },
        { id: "P1", parent: "G1", children: %w[P3 P4], state: "done",
          title: "the piece with two under it" },
        { id: "P3", parent: "P1", children: [], state: "live",
          title: "first leaf" },
        { id: "P4", parent: "P1", children: [], state: "waiting",
          title: "second leaf", waits: %w[P3] },
        { id: "P2", parent: "G1", children: [], state: "done",
          waits: %w[P4],
          title: "a very long title that wraps over two lines and is " \
                 "then cut off with an ellipsis at the end" },
        { id: "G2", parent: nil, children: [], state: "done",
          title: "the other goal" }
    ].freeze

    def setup
        super
        return if system("node", "--version", out: File::NULL)

        skip "node is not installed"
    end

    # The result of the expression in node, as parsed JSON; `L` (the
    # layout) and `tree` are in scope.
    def run_js(expression)
        script = "const L = require(process.argv[1]); " \
                 "const tree = #{JSON.generate(TREE)}; " \
                 "console.log(JSON.stringify(#{expression}))"
        out, status = Open3.capture2e("node", "-e", script, LAYOUT)

        assert_predicate status, :success?, out
        JSON.parse(out)
    end

    # The map's boxes by id, with every thread open unless `open` (a
    # JavaScript function of an id) says otherwise.
    def boxes(open = "() => true")
        run_js("L.map(tree, #{open}).boxes").to_h { [it["id"], it] }
    end

    # The `key` of each of the boxes `ids` in `at`.
    def values(at, ids, key) = ids.map { at.fetch(it).fetch(key) }
end
