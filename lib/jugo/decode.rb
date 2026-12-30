module Jugo
  class Decode < Data.define(:message, :frequency, :time_offset, :slot)
    def initialize(message:, frequency:, time_offset:, slot: nil)
      super
    end
  end
end
