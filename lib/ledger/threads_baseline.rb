# frozen_string_literal: true

module Ledger
    # The before-measures of the threads design: the table of a baseline
    # file, one line per session length, a header naming the columns as
    # `NAME/h (n)` and cells `RATE (COUNT)`, rates per active hour. Only
    # the row `all` is read.
    #
    #     base = ThreadsBaseline.read(path)
    #     base.rate("poll")   # => 0.75
    #     base.hours          # => 579.1
    class ThreadsBaseline
        class Unreadable < StandardError; end

        ALL = /\Aall\s+(?<sessions>\d+)\s+\d+\s+(?<hours>\d+(?:\.\d+)?)\s+
               (?<cells>.*)\z/x
        COLUMN = %r{(\w+)/h \(n\)}
        CELL = /(\d+(?:\.\d+)?) \((\d+)\)/

        attr_reader :path, :sessions, :hours

        # The baseline file at PATH; Unreadable when it names no row
        # `all` with its columns.
        def self.read(path)
            lines = File.readlines(path, chomp: true)
            found = lines.filter_map { ALL.match(it) }.first
            rates = found && rates(columns(lines), found[:cells])
            raise Unreadable, "#{path}: no row `all`" unless rates

            new(path, rates, sessions: found[:sessions].to_i,
                             hours: Float(found[:hours]))
        end

        # The names of the header's columns.
        def self.columns(lines)
            lines.grep(/\Asessions\s/).first.to_s.scan(COLUMN).flatten
        end

        # The rate of each of NAMES in CELLS; nil when a cell is lacking.
        def self.rates(names, cells)
            cells = cells.scan(CELL)
            return if names.empty? || cells.size < names.size

            names.zip(cells.map { Float(it.first) }).to_h
        end

        def initialize(path, rates, sessions:, hours:)
            @path = path
            @rates = rates
            @sessions = sessions
            @hours = hours
        end

        # The rate per active hour of COLUMN, nil when it has none.
        def rate(column) = @rates[column]
    end
end
