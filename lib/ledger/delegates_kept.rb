# frozen_string_literal: true

module Ledger
    module Delegates
        # The session files as a long-lived reader sees them: a file is
        # read and split once and again only when its size or time moves,
        # and what is made of all of them (`read`'s hash) is made again
        # only when one of them did. A viewer asks many times a second
        # (every page it draws, every stream tick); the files are
        # append-only, so a size or a time that stands means the lines
        # stand.
        module Kept
            @lines = {}
            @reads = {}
            @lock = Mutex.new

            class << self
                # The split lines of the file PATH, frozen; [] when it is
                # not a file.
                def lines(path)
                    stat = File.stat(path)
                    return [] unless stat.file?

                    held(@lines, path, signature(stat)) do
                        split(File.readlines(path, chomp: true))
                    end
                rescue SystemCallError
                    @lock.synchronize { @lines.delete(path) }
                    []
                end

                # What the block makes of the files of DIR touched in the
                # last `within` seconds, each handed to it as its split
                # lines: kept while no file is added, changed or aged out.
                def read(dir, within)
                    files = touched(dir, within)
                    held(@reads, dir, files) do
                        yield(files.map { lines(it.first) })
                    end
                end

                private

                # The value kept in STORE under KEY while SIGN stands, else
                # the block's, frozen and kept.
                def held(store, key, sign)
                    kept = @lock.synchronize { store[key] }
                    return kept.last if kept&.first == sign

                    made = yield.freeze
                    @lock.synchronize { store[key] = [sign, made] }
                    made
                end

                # [[path, time, size]] of the files of DIR touched in the
                # last WITHIN seconds.
                def touched(dir, within)
                    Dir.glob(File.join(dir, "*")).filter_map do |path|
                        stat = File.stat(path)
                        next unless fresh?(stat, within)

                        [path, *signature(stat)]
                    rescue SystemCallError
                        nil
                    end
                end

                def fresh?(stat, within)
                    stat.file? && Time.now - stat.mtime <= within
                end

                def signature(stat) = [stat.mtime, stat.size]

                def split(raw) = raw.map { it.split("\t", -1).freeze }
            end
        end
    end
end
