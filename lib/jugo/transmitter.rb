require 'tmpdir'
require 'jugo/clock'
require 'jugo/encoder'
require 'jugo/message'
require 'jugo/mode'
require 'jugo/slot'

module Jugo
  class Transmitter
    class MissedSlot < StandardError; end

    def initialize(audio_sink:, mode: :ft8, clock: Clock.new, encoder: Encoder.new(mode: mode), tolerance: 0.25)
      @mode = Mode.fetch(mode)
      @audio_sink = audio_sink
      @clock = clock
      @encoder = encoder
      @tolerance = tolerance
    end

    def transmit(text, frequency:, parity: nil, slot: nil)
      raise ArgumentError, 'pass a slot or a parity' if slot.nil? && parity.nil?

      message = Message.encode(text)
      slot ||= Slot.following(@clock.now, parity: parity, duration: @mode.slot_duration)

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
