require 'jugo/alsa_audio_sink'
require 'jugo/capture_cards'
require 'jugo/console'
require 'jugo/alsa_audio_source'
require 'jugo/clock'
require 'jugo/cq'
require 'jugo/encoder'
require 'jugo/ft8_library'
require 'jugo/message'
require 'jugo/mode'
require 'jugo/reception'
require 'jugo/decode'
require 'jugo/decoder'
require 'jugo/slot'
require 'jugo/transmitter'
require 'jugo/transcript'
require 'jugo/receiver'
require 'jugo/profile'
require 'jugo/qso'
require 'jugo/schedule'

module Jugo
  def self.library
    @library ||= Ft8Library.new(ENV.fetch('JUGO_FT8_LIB'))
  end
end
