# frozen_string_literal: true

# How often a module function is called while a block runs, the calls
# still made.
module CountedCalls
    # The number of calls to TARGET's NAME made by the block.
    def calls_of(target, name)
        count = 0
        original = target.method(name)
        target.define_singleton_method(name) do |*args, **opts, &blk|
            count += 1
            original.call(*args, **opts, &blk)
        end
        yield
        count
    ensure
        target.define_singleton_method(name, original)
    end
end
