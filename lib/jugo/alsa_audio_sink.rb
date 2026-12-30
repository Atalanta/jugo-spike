module Jugo
  class AlsaAudioSink
    class PlaybackError < StandardError; end

    def initialize(device: 'default', player: 'aplay')
      @device = device
      @player = player
    end

    def play(path)
      played = system(@player, '-q', '-D', @device, path)
      raise PlaybackError, "#{@player} failed for device #{@device.inspect}" unless played
    end
  end
end
