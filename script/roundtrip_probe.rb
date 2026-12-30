# Proves Ruby can call C: packs an FT8 message with ft8_lib via Fiddle,
# then unpacks it again.
require 'fiddle'

FTX_MESSAGE_RC_OK = 0
FTX_MESSAGE_T_SIZE = 12 # uint8_t payload[10]; uint16_t hash;
FTX_MAX_MESSAGE_LENGTH = 35
FTX_MESSAGE_OFFSETS_T_SIZE = 20 # ftx_field_t types[3]; int16_t offsets[3];

TEXT = 'CQ 2E0IHM IO90'

lib = Fiddle.dlopen(ENV.fetch('JUGO_FT8_LIB'))
encode = Fiddle::Function.new(
  lib['ftx_message_encode'],
  [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP],
  Fiddle::TYPE_INT
)
decode = Fiddle::Function.new(
  lib['ftx_message_decode'],
  [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP],
  Fiddle::TYPE_INT
)

message = Fiddle::Pointer.malloc(FTX_MESSAGE_T_SIZE, Fiddle::RUBY_FREE)
rc = encode.call(message, nil, TEXT)
abort "ftx_message_encode returned #{rc}" unless rc == FTX_MESSAGE_RC_OK
puts message[0, 10].unpack1('H*')

text = Fiddle::Pointer.malloc(FTX_MAX_MESSAGE_LENGTH, Fiddle::RUBY_FREE)
offsets = Fiddle::Pointer.malloc(FTX_MESSAGE_OFFSETS_T_SIZE, Fiddle::RUBY_FREE)
rc = decode.call(message, nil, text, offsets)
abort "ftx_message_decode returned #{rc}" unless rc == FTX_MESSAGE_RC_OK

decoded = text.to_s
puts decoded
abort "expected #{TEXT.inspect}, got #{decoded.inspect}" unless decoded == TEXT
