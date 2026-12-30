require 'fiddle'

module Jugo
  class Ft8Library
    class PackError < StandardError; end
    class DecodeError < StandardError; end
    class SynthesisError < StandardError; end

    RC_OK = 0
    MESSAGE_SIZE = 12
    PAYLOAD_SIZE = 10
    TEXT_SIZE = 35
    OFFSETS_SIZE = 20
    DECODE_SIZE = 24
    FREQUENCY_OFFSET = 12
    MAX_DECODES = 50
    PROTOCOLS = { ft8: 0, ft4: 1 }.freeze
    POINTER = Fiddle::TYPE_VOIDP

    def initialize(path)
      handle = Fiddle.dlopen(path)
      @encode = bind(handle, 'ftx_message_encode', [POINTER, POINTER, POINTER])
      @decode = bind(handle, 'ftx_message_decode', [POINTER, POINTER, POINTER, POINTER])
      @decode_wav = bind(handle, 'jugo_decode_wav', [POINTER, Fiddle::TYPE_INT, POINTER, Fiddle::TYPE_INT])
      @encode_wav = bind(handle, 'jugo_encode_wav', [POINTER, Fiddle::TYPE_INT, Fiddle::TYPE_FLOAT, Fiddle::TYPE_FLOAT, POINTER])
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

    def decode_wav(path, protocol: :ft8)
      records = allocate(DECODE_SIZE * MAX_DECODES)
      count = @decode_wav.call(path, protocol_id(protocol), records, MAX_DECODES)
      raise DecodeError, "cannot decode #{path.inspect}" if count.negative?

      Array.new(count) { |index| read_decode(records[index * DECODE_SIZE, DECODE_SIZE]) }
    end

    def synthesize_wav(payload, frequency, level, path, protocol: :ft8)
      code = @encode_wav.call(payload, protocol_id(protocol), frequency, level, path)
      raise SynthesisError, "cannot write #{path.inspect}" unless code.zero?
    end

    private

    def protocol_id(protocol)
      PROTOCOLS.fetch(protocol) { raise ArgumentError, "protocol must be one of #{PROTOCOLS.keys.join(', ')}, got #{protocol.inspect}" }
    end

    def read_decode(record)
      frequency, time_offset, snr = record[FREQUENCY_OFFSET, 12].unpack('fff')
      [record[0, PAYLOAD_SIZE], frequency, time_offset, snr]
    end

    def bind(handle, name, argument_types)
      Fiddle::Function.new(handle[name], argument_types, Fiddle::TYPE_INT)
    end

    def allocate(size)
      Fiddle::Pointer.malloc(size, Fiddle::RUBY_FREE)
    end
  end
end
