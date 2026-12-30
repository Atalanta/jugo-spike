# Proves Ruby can call C: packs an FT8 message with ft8_lib via Fiddle.
require 'fiddle'

FTX_MESSAGE_RC_OK = 0
FTX_MESSAGE_T_SIZE = 12 # uint8_t payload[10]; uint16_t hash;

lib = Fiddle.dlopen(ENV.fetch('JUGO_FT8_LIB'))
encode = Fiddle::Function.new(
  lib['ftx_message_encode'],
  [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP],
  Fiddle::TYPE_INT
)

message = Fiddle::Pointer.malloc(FTX_MESSAGE_T_SIZE, Fiddle::RUBY_FREE)
rc = encode.call(message, nil, 'CQ 2E0IHM IO90')
abort "ftx_message_encode returned #{rc}" unless rc == FTX_MESSAGE_RC_OK

puts message[0, 10].unpack1('H*')
