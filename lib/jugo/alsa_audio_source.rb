require 'tmpdir'

module Jugo
  class AlsaAudioSource
    class CaptureError < StandardError; end

    SAMPLE_RATE = 12_000
    TAIL_SECONDS = 0.4

    def initialize(device: 'default', recorder: 'arecord')
      @device = device
      @recorder = recorder
    end

    def capture(slot)
      Dir.mktmpdir('jugo') do |directory|
        path = File.join(directory, "#{slot.start.strftime('%Y%m%dT%H%M%SZ')}.wav")
        record(slot, path)
        yield path
      end
    end

    private

    def samples(slot)
      ((slot.duration - TAIL_SECONDS) * SAMPLE_RATE).round
    end

    def record(slot, path)
      recorded = system(
        @recorder, '-q', '-D', @device, '-t', 'wav', '-f', 'S16_LE',
        '-r', SAMPLE_RATE.to_s, '-c', '1', "--samples=#{samples(slot)}", path
      )
      raise CaptureError, "#{@recorder} failed for device #{@device.inspect}" unless recorded
    end
  end
end
