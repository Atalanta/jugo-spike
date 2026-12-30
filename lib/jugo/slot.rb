module Jugo
  class Slot < Data.define(:start, :duration)
    DURATION = 15
    PARITIES = %i[even odd].freeze

    def self.following(time, parity: nil, duration: DURATION)
      raise ArgumentError, "parity must be one of #{PARITIES.inspect}, got #{parity.inspect}" unless parity.nil? || PARITIES.include?(parity)

      index = (time.to_r / duration).floor + 1
      slot = new(start: Time.at(index * duration.to_r).utc, duration: duration)
      parity.nil? || slot.parity == parity ? slot : slot.next
    end

    def initialize(start:, duration: DURATION)
      super
    end

    def parity
      (start.to_r / duration).floor.even? ? :even : :odd
    end

    def even?
      parity == :even
    end

    def odd?
      parity == :odd
    end

    def next
      self.class.new(start: start + duration, duration: duration)
    end
  end
end
