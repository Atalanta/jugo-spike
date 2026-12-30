module Jugo
  class Mode < Data.define(:name, :slot_duration)
    FT8 = new(name: :ft8, slot_duration: 15)
    FT4 = new(name: :ft4, slot_duration: 7.5)
    ALL = [FT8, FT4].freeze

    def self.fetch(mode)
      return mode if mode.is_a?(self)

      ALL.find { |candidate| candidate.name == mode } ||
        raise(ArgumentError, "mode must be one of #{ALL.map(&:name).join(', ')}, got #{mode.inspect}")
    end
  end
end
