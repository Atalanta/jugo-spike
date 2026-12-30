module Jugo
  module Console
    def ft4
      use_mode(:ft4)
      'FT4'
    end

    def ft8
      use_mode(:ft8)
      'FT8'
    end

    private

    def use_mode(mode)
      @mode = mode
      @rx = Receiver.new(audio_source: @audio_source, mode: mode, clock: clock)
      @tx = Transmitter.new(audio_sink: @audio_sink, mode: mode, clock: clock, encoder: encoder_for(mode))
    end

    def encoder_for(mode)
      @encoder || Encoder.new(mode: mode)
    end

    def clock
      @clock ||= Clock.new
    end
  end
end
