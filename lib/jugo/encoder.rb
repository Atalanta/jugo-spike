require 'jugo/ft8_library'

module Jugo
  class Encoder
    WriteError = Ft8Library::SynthesisError

    DEFAULT_LEVEL = 0.2

    def initialize(library: Jugo.library)
      @library = library
    end

    def encode(message, frequency:, path:, level: DEFAULT_LEVEL)
      raise ArgumentError, "level must be above 0 and at most 1, got #{level}" unless level.positive? && level <= 1

      @library.synthesize_wav(message.payload, frequency, level, path)
    end
  end
end
