require 'jugo/ft8_library'

module Jugo
  class Message
    EncodeError = Ft8Library::PackError

    attr_reader :payload

    def self.encode(text, library: Jugo.library)
      new(library.pack(text), library)
    end

    def self.from_payload(payload, library: Jugo.library)
      new(payload, library)
    end

    def initialize(payload, library)
      @payload = payload.dup.freeze
      @library = library
    end

    def text
      @library.unpack(payload)
    end

    def ==(other)
      other.is_a?(self.class) && payload == other.payload
    end
    alias eql? ==

    def hash
      payload.hash
    end

    def inspect
      "#<#{self.class} #{text.inspect}>"
    end
  end
end
