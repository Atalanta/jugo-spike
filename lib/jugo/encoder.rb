require 'jugo/ft8_library'
require 'jugo/mode'

module Jugo
  class Encoder
    WriteError = Ft8Library::SynthesisError

    def initialize(library: Jugo.library, mode: Mode::FT8)
      @library = library
      @mode = Mode.fetch(mode)
    end

    def encode(message, frequency:, path:)
      @library.synthesize_wav(message.payload, frequency, path, protocol: @mode.name)
    end
  end
end
