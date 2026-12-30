require 'jugo/decode'
require 'jugo/ft8_library'
require 'jugo/message'
require 'jugo/mode'

module Jugo
  class Decoder
    DecodeError = Ft8Library::DecodeError

    def initialize(library: Jugo.library, mode: Mode::FT8)
      @library = library
      @mode = Mode.fetch(mode)
    end

    def decode(path)
      @library.decode_wav(path, protocol: @mode.name).map do |payload, frequency, time_offset, snr|
        Decode.new(
          message: Message.from_payload(payload, library: @library),
          frequency: frequency,
          time_offset: time_offset,
          snr: snr
        )
      end
    end
  end
end
