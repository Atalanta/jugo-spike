require 'fiddle'

module Jugo
  class Ft8Library
    class PackError < StandardError; end

    RC_OK = 0
    MESSAGE_SIZE = 12
    PAYLOAD_SIZE = 10
    TEXT_SIZE = 35
    OFFSETS_SIZE = 20

    def initialize(path)
      handle = Fiddle.dlopen(path)
      @encode = bind(handle, 'ftx_message_encode', 3)
      @decode = bind(handle, 'ftx_message_decode', 4)
    end

    def pack(text)
      message = allocate(MESSAGE_SIZE)
      code = @encode.call(message, nil, text)
      raise PackError, "cannot pack #{text.inspect} (code #{code})" unless code == RC_OK

      message[0, PAYLOAD_SIZE]
    end

    def unpack(payload)
      message = allocate(MESSAGE_SIZE)
      message[0, MESSAGE_SIZE] = payload.ljust(MESSAGE_SIZE, "\0")
      text = allocate(TEXT_SIZE)
      @decode.call(message, nil, text, allocate(OFFSETS_SIZE))
      text.to_s
    end

    private

    def bind(handle, name, argument_count)
      Fiddle::Function.new(handle[name], [Fiddle::TYPE_VOIDP] * argument_count, Fiddle::TYPE_INT)
    end

    def allocate(size)
      Fiddle::Pointer.malloc(size, Fiddle::RUBY_FREE)
    end
  end
end
