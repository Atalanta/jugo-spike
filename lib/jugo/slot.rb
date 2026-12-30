module Jugo
  class Slot < Data.define(:start)
    DURATION = 15

    def self.following(time)
      new(start: Time.at((time.to_i / DURATION + 1) * DURATION).utc)
    end
  end
end
