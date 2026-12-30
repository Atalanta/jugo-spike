require 'tmpdir'
require 'jugo/clock'
require 'jugo/encoder'
require 'jugo/message'
require 'jugo/slot'

module Jugo
  class Transmitter
    class MissedSlot < StandardError; end

    def initialize(audio_sink:, clock: Clock.new, encoder: Encoder.new, tolerance: 0.25)
      @audio_sink = audio_sink
      @clock = clock
      @encoder = encoder
      @tolerance = tolerance
    end

    def transmit(text, frequency:, parity:)
      message = Message.encode(text)
      slot = Slot.following(@clock.now, parity: parity)

      Dir.mktmpdir('jugo') do |directory|
        path = File.join(directory, 'tx.wav')
        @encoder.encode(message, frequency: frequency, path: path)
        wait_for(slot)
        @audio_sink.play(path)
      end

      slot
    end

    private

    def wait_for(slot)
      @clock.sleep_until(slot.start) while @clock.now < slot.start

      lateness = @clock.now - slot.start
      return unless lateness > @tolerance

      raise MissedSlot, "slot at #{slot.start.iso8601(3)} missed by #{lateness.round(3)} s, tolerance #{@tolerance} s"
    end
  end
end
