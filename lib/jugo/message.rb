require 'fiddle'

module Jugo
  class Message
    class EncodeError < StandardError; end

    RC_OK = 0
    STRUCT_SIZE = 12
    PAYLOAD_SIZE = 10
    TEXT_SIZE = 35
    OFFSETS_SIZE = 20

    LIBRARY = Fiddle.dlopen(ENV.fetch('JUGO_FT8_LIB'))
    ENCODE = Fiddle::Function.new(
      LIBRARY['ftx_message_encode'],
      [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP],
      Fiddle::TYPE_INT
    )
    DECODE = Fiddle::Function.new(
      LIBRARY['ftx_message_decode'],
      [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP],
      Fiddle::TYPE_INT
    )

    def self.encode(text)
      struct = allocate_struct
      rc = ENCODE.call(struct, nil, text)
      raise EncodeError, "cannot encode #{text.inspect} (code #{rc})" unless rc == RC_OK

      new(struct)
    end

    def self.from_payload(payload)
      struct = allocate_struct
      struct[0, STRUCT_SIZE] = payload.ljust(STRUCT_SIZE, "\0")
      new(struct)
    end

    def self.allocate_struct
      Fiddle::Pointer.malloc(STRUCT_SIZE, Fiddle::RUBY_FREE)
    end
    private_class_method :allocate_struct

    def initialize(struct)
      @struct = struct
    end

    def payload
      @struct[0, PAYLOAD_SIZE]
    end

    def text
      buffer = Fiddle::Pointer.malloc(TEXT_SIZE, Fiddle::RUBY_FREE)
      offsets = Fiddle::Pointer.malloc(OFFSETS_SIZE, Fiddle::RUBY_FREE)
      DECODE.call(@struct, nil, buffer, offsets)
      buffer.to_s
    end
  end
end
