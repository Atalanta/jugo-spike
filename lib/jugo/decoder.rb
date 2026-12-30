require 'jugo/decode'
require 'jugo/ft8_library'
require 'jugo/message'

module Jugo
  class Decoder
    DecodeError = Ft8Library::DecodeError

    def initialize(library: Jugo.library)
      @library = library
    end

    def decode(path)
      @library.decode_wav(path).map do |payload, frequency, time_offset|
        Decode.new(
          message: Message.from_payload(payload, library: @library),
          frequency: frequency,
          time_offset: time_offset
        )
      end
    end
  end
end
