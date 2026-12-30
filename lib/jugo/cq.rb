module Jugo
  class Cq
    DIRECTIVES = %w[DX].freeze

    def self.station(text)
      fields = text.to_s.split
      return unless fields.shift == 'CQ'

      fields.shift if DIRECTIVES.include?(fields.first)
      fields.first
    end
  end
end
