# frozen_string_literal: true

require "fileutils"

# The edit record a session leaves beside the journal (`edits/SESSION`),
# whose time is the session's last edit: what a test makes to say the
# session worked until then.
module EditRecordFile
    # The record of SESSION beside the journal at PATH, last changed at
    # MS (epoch milliseconds); -> its path.
    def self.touch(path, session, ms)
        file = File.join(File.dirname(path), "edits", session)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, "/work/edited\n")
        time = Time.at(ms / 1000.0)
        File.utime(time, time, file)
        file
    end
end
