require 'tmpdir'

module Jugo
  class AlsaAudioSource
    class CaptureError < StandardError; end

    SAMPLE_RATE = 12_000
    SAMPLES = 175_200

    def initialize(device: 'default', recorder: 'arecord')
      @device = device
      @recorder = recorder
    end

    def capture(slot)
      Dir.mktmpdir('jugo') do |directory|
        path = File.join(directory, "#{slot.start.strftime('%Y%m%dT%H%M%SZ')}.wav")
        record(path)
        yield path
      end
    end

    private

    def record(path)
      recorded = system(
        @recorder, '-q', '-D', @device, '-t', 'wav', '-f', 'S16_LE',
        '-r', SAMPLE_RATE.to_s, '-c', '1', "--samples=#{SAMPLES}", path
      )
      raise CaptureError, "#{@recorder} failed for device #{@device.inspect}" unless recorded
    end
  end
end
