# frozen_string_literal: true

require_relative "reading"
require_relative "text"
require_relative "thread_state"
require_relative "threads_ask_nodes"
require_relative "threads_edges"
require_relative "threads_open_inside"

module LedgerViewer
    module Render
        # The ledger as a tree of threads, derived from its Reading and
        # never stored: goals are the roots; an item hangs under its
        # parent, the edge the ledger holds (`tree` of its JSON); one
        # without a parent stays under a goal: a piece and a question
        # under the goal their criteria serve, else under the first goal,
        # a noticed line under the first goal. An ask hangs under the item
        # it sits under (else the first goal). Each node has a state
        # (STATES, ThreadState) and its next step is the one the ledger
        # holds, else a piece's doing line, else its plan; its return
        # point is the one the ledger holds.
        #
        #     tree = ThreadsTree.new(reading, facts)
        #     tree.roots            # the goals
        #     tree.path("P3")       # [goal, P3]
        #     tree.children(node)   # the nodes under it, in order
        #     tree.here             # the item written most recently
        #
        # `facts` is what the document does not hold (Facts): the ids of
        # the noticed lines, the times of every item, the item written
        # last. `criterion_goal` maps a criterion id to the goal it
        # belongs to ({"D1" => "G2"}); no criterion names its goal today,
        # so every one falls under the first.
        class ThreadsTree
            include ThreadsAskNodes
            include ThreadsEdges

            # The states a node can be in, as the page says them.
            STATES = %i[unopened live waiting parked done dropped].freeze

            # noticed: [[Z<n>, line, kept]] of the live noticed lines; times:
            # {id => [opened, last touched]} as Time; here: the id of the
            # item the session wrote last, or nil.
            Facts = Data.define(:noticed, :times, :here)
            NONE = Facts.new(noticed: [].freeze, times: {}.freeze, here: nil)

            # One thread: `parent` the id above it (nil for a goal),
            # `children` the ids under it, `parented` whether the ledger
            # gives it that parent (else it stands under a goal for want of
            # one), `next_step` what comes next and `return_point` where
            # to come back to (nil when the ledger says none), `reason` the
            # words that say why it stands in its state, `opened` and
            # `touched` Time
            # or nil; `open_inside` how many threads under a done one are
            # live or waiting (0 for any other), for a thread that says it
            # is done while work goes on inside it; `unread` whether it is
            # an ask answered and not read.
            Node = Data.define(:kind, :id, :title, :state, :parent, :parented,
                               :children, :next_step, :return_point, :reason,
                               :opened, :touched, :open_inside, :unread) do
                def word = state.to_s
            end

            attr_reader :nodes, :reading

            def initialize(reading, facts = NONE, criterion_goal: {})
                @reading = reading
                @facts = facts
                @criterion_goal = criterion_goal
                @tree = reading.tree
                @first = first_root
                @nodes = order(build)
            end

            def [](id) = index[id]

            def roots = nodes.select { it.parent.nil? }

            def children(node) = node.children.map { index.fetch(it) }

            def parent(node) = node.parent && index.fetch(node.parent)

            # The nodes from the root down to ID, itself last; [] for an
            # id the tree lacks.
            def path(id)
                node = index[id]
                node ? [*path(node.parent), node] : []
            end

            # The item the session wrote last, or nil.
            def here = index[@facts.here]

            # The node the views centre on when none is chosen: where the
            # session is, else the first goal.
            def default = here || roots.first

            # The nodes waiting, in the tree's order.
            def waiting = nodes.select { it.state == :waiting }

            private

            def index = @index ||= nodes.to_h { [it.id, it] }

            def build = [*goals, *pieces, *questions, *noticed, *asks]

            # A node of `kind` and `id`; `fields` its title and state, and
            # its parent, step and reason when it has them.
            def node(kind, id, **fields)
                opened, touched = @facts.times.fetch(id, [nil, nil])
                title = Text.shorten(squish(fields.fetch(:title)), 140)
                Node.new(kind:, id:, title:, state: fields.fetch(:state),
                         children: [], reason: fields[:reason], opened:,
                         touched:, open_inside: 0, unread: false,
                         **placed(id, fields[:parent], fields[:step]))
            end

            def goals
                @reading.goals.map do |goal|
                    done = goal["done"]
                    node(:goal, goal["id"], title: goal_title(goal),
                                            state: done ? :done : :live,
                                            reason: goal["done_evidence"])
                end
            end

            def goal_title(goal)
                [goal["title"], goal["short"], goal["quote"]]
                    .find { !squish(it).empty? }
            end

            def pieces
                @reading.pieces.map do |piece|
                    state, reason = ThreadState.of_piece(piece)
                    node(:piece, piece["id"], title: piece["title"], state:,
                                              reason:,
                                              parent: parent_of(piece["for"]),
                                              step: ThreadState.step(piece))
                end
            end

            def questions
                open = @reading.questions.map { question(it, :waiting) }
                done = @reading.closed_questions.map { question(it, :done) }
                [*open, *done]
            end

            def question(question, state)
                reason = state == :done ? "answered" : "your answer"
                parent = question_parent(question)
                node(:question, question["id"], title: question["title"],
                                                state:, reason:, parent:)
            end

            def question_parent(question)
                served = question["see"].grep(/\AD\d+\z/)
                piece = @reading.pieces.find { it["id"] == question["by"] }
                goal_of(served) || (piece && goal_of(piece["for"])) || @first
            end

            def noticed
                @facts.noticed.map do |id, line, kept|
                    node(:noticed, id, title: line.sub(/\A- /, ""),
                                       state: :unopened, parent: @first,
                                       reason: ThreadState.of_noticed(kept))
                end
            end

            # The goal the criteria IDS belong to: the first one that
            # names its goal, else the first goal.
            def parent_of(ids) = goal_of(ids) || @first

            def goal_of(ids) = ids.filter_map { @criterion_goal[it] }.first

            # The nodes in the order the outline lists them: each goal
            # with its items under it, those in the order built. Children
            # are filled in here, nodes being immutable.
            def order(list)
                by = list.group_by(&:parent)
                list.map { it.with(children: by.fetch(it.id, []).map(&:id)) }
                    .then { |all| walk(all, by.fetch(nil, [])) }
            end

            def walk(all, roots)
                index = ThreadsOpenInside.fill(all).to_h { [it.id, it] }
                roots.flat_map { dfs(index, index.fetch(it.id)) }
            end

            def dfs(index, node)
                [node, *node.children.flat_map { dfs(index, index.fetch(it)) }]
            end

            def squish(text) = Text.strip(text.to_s.gsub(Text::BLANKS, " "))
        end
    end
end
