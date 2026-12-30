module Jugo
  class Slot < Data.define(:start)
    DURATION = 15
    PARITIES = %i[even odd].freeze

    def self.following(time, parity: nil)
      raise ArgumentError, "parity must be one of #{PARITIES.inspect}, got #{parity.inspect}" unless parity.nil? || PARITIES.include?(parity)

      slot = new(start: Time.at((time.to_i / DURATION + 1) * DURATION).utc)
      parity.nil? || slot.parity == parity ? slot : slot.next
    end

    def parity
      (start.to_i / DURATION).even? ? :even : :odd
    end

    def even?
      parity == :even
    end

    def odd?
      parity == :odd
    end

    def next
      self.class.new(start: start + DURATION)
    end
  end
end
