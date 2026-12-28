# frozen_string_literal: true

require "open3"

require "ledger/gate_stamp"

# A green verdict of bin/gate-run.sh for the staged tree of a scratch
# repository, for the tests whose subject is what a green gate unlocks, not
# the gate: the verdict line is filed as `run` files it, under the gate and
# the environment key `require` names for the tree, without running the
# gate's steps. The tests of the check itself run the script
# (test/ledger/githook_test.rb).
module GreenGate
    GATE = "true\n"

    # The staged tree of REPO (@repo by default), now green.
    def green_gate(repo = @repo)
        gate_file(repo)
        tree = Ledger::GateStamp.tree(repo)
        verdicts = File.join(Ledger::GateStamp.common_dir(repo), "gate",
                             "verdicts")
        line = "#{tree} #{keys_of(repo, tree)} green 2026-12-27\n"
        File.write(verdicts, line, mode: "a")
        tree
    end

    private

    # "ENV GATE": the keys `require` names for TREE of REPO.
    def keys_of(repo, tree)
        out, = Open3.capture2e(Ledger::GateStamp::GATE_RUN, "require", tree,
                               chdir: repo)
        gate, env = out.match(/\(gate (\w+), env (\h+)\)/)&.captures
        raise "gate-run has no gate for #{tree}: #{out}" unless gate

        "#{env} #{gate}"
    end

    # The .gate the tree needs to have a verdict, staged when the index
    # holds none.
    def gate_file(repo)
        held, = Open3.capture2("git", "-C", repo, "ls-files", ".gate")
        return unless held.empty?

        File.write(File.join(repo, ".gate"), GATE)
        system("git", "-C", repo, "add", ".gate", exception: true)
    end
end
