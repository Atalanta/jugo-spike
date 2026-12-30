module Jugo
  class Decode < Data.define(:message, :frequency, :time_offset, :snr, :slot)
    def initialize(message:, frequency:, time_offset:, snr:, slot: nil)
      super
    end
  end
end
