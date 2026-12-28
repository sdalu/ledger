# frozen_string_literal: true

# A write time that is today whatever the hour the suite runs at: an hour
# before now is yesterday between 00:00 and 01:00, which the line says with
# a date.
module NoonToday
    # Noon today, local time, in milliseconds.
    def noon_today
        today = Time.now
        Time.new(today.year, today.month, today.day, 12).to_i * 1000
    end
end
