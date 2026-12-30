module Jugo
  class Clock
    def now
      Time.now
    end

    def sleep_until(time)
      sleep([time - now, 0].max)
    end
  end
end
