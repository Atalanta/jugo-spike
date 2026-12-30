require 'jugo/ft8_library'
require 'jugo/mode'

module Jugo
  class Encoder
    WriteError = Ft8Library::SynthesisError

    DEFAULT_LEVEL = 0.2

    def initialize(library: Jugo.library, mode: Mode::FT8)
      @library = library
      @mode = Mode.fetch(mode)
    end

    def encode(message, frequency:, path:, level: DEFAULT_LEVEL)
      raise ArgumentError, "level must be above 0 and at most 1, got #{level}" unless level.positive? && level <= 1

      @library.synthesize_wav(message.payload, frequency, level, path, protocol: @mode.name)
    end
  end
end
