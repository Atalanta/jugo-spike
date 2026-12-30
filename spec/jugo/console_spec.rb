require 'support/fake_audio_sink'
require 'support/fake_clock'
require 'support/fake_encoder'

RSpec.describe Jugo::Console do
  subject(:console) { Object.new.extend(described_class) }

  let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22)) }

  before do
    console.instance_variable_set(:@audio_source, :source)
    console.instance_variable_set(:@audio_sink, FakeAudioSink.new(clock: clock))
    console.instance_variable_set(:@clock, clock)
    console.instance_variable_set(:@encoder, FakeEncoder.new(clock: clock))
    console.instance_variable_set(:@frequency, 1500)
  end

  it 'names FT4 and uses 7.5 second slots without changing the audio frequency' do
    expect(console.ft4).to eq('FT4')
    expect(console.instance_variable_get(:@rx).slot_duration).to eq(7.5)
    expect(console.instance_variable_get(:@frequency)).to eq(1500)

    slot = console.instance_variable_get(:@tx).transmit('CQ 2E0IHM IO90', frequency: 1500, parity: :even)

    expect(slot.duration).to eq(7.5)
  end

  it 'names FT8 and uses 15 second slots' do
    console.ft4

    expect(console.ft8).to eq('FT8')
    expect(console.instance_variable_get(:@rx).slot_duration).to eq(15)

    slot = console.instance_variable_get(:@tx).transmit('CQ 2E0IHM IO90', frequency: 1500, parity: :even)

    expect(slot.duration).to eq(15)
  end

  it 'sends the next CQ at the chosen audio frequency' do
    sending = RecordingTransmitter.new
    console.instance_variable_set(:@tx, sending)
    console.instance_variable_set(:@rx, QuietReceiver.new)
    console.instance_variable_set(:@call, '2E0IHM')
    console.instance_variable_set(:@grid, 'IO90')
    console.instance_variable_set(:@parity, :even)
    console.instance_variable_set(:@heard, {})

    expect(console.freq(1200)).to eq(1200)
    console.cq

    expect(sending.sent.first).to include(frequency: 1200, text: 'CQ 2E0IHM IO90')
  end

  it 'sends the next CQ on the chosen parity' do
    sending = RecordingTransmitter.new
    console.instance_variable_set(:@tx, sending)
    console.instance_variable_set(:@rx, QuietReceiver.new)
    console.instance_variable_set(:@call, '2E0IHM')
    console.instance_variable_set(:@grid, 'IO90')
    console.instance_variable_set(:@frequency, 1500)
    console.instance_variable_set(:@heard, {})

    expect(console.odd).to eq(:odd)
    console.cq
    expect(console.even).to eq(:even)
    console.cq

    expect(sending.sent.map { |sent| sent[:parity] }).to eq(%i[odd even])
  end

  it 'will not answer a CQ chosen before the mode change' do
    slot = Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 0))
    console.instance_variable_set(:@cqs, [
      Struct.new(:message, :slot).new(Struct.new(:text).new('CQ G4ABC IO91'), slot)
    ])
    console.instance_variable_set(:@call, '2E0IHM')
    console.instance_variable_set(:@grid, 'IO90')

    console.ft8

    expect { console.answer(1) }.to raise_error('Select a CQ')
  end

  it 'names the station, mode, parity and audio frequency' do
    console.instance_variable_set(:@call, '2E0IHM')
    console.instance_variable_set(:@grid, 'IO90')
    console.instance_variable_set(:@mode, :ft4)
    console.instance_variable_set(:@parity, :odd)
    console.instance_variable_set(:@frequency, 1200)

    expect(console.status).to eq("2E0IHM IO90\nFT4 odd 1200 Hz")
  end

  it 'returns the latest copy of each station from the last listen' do
    decode = Struct.new(:message, :snr).new(Struct.new(:text).new('2E0IHM G4ABC IO91'), -8.2)
    console.instance_variable_set(:@rx, QuietReceiver.new([decode]))
    console.instance_variable_set(:@heard, {})

    console.listen

    expect(console.heard.fetch('G4ABC')).to eq(decode)
  end

  it 'lists the operating commands' do
    expect(console.help).to eq(<<~COMMANDS.chomp)
      ft4      switch to FT4
      ft8      switch to FT8
      freq     set the transmit audio frequency
      even     transmit on even slots
      odd      transmit on odd slots
      status   show the station, mode, parity and audio frequency
      heard    stations from the last listen
      cqs      listen and list CQ calls
      answer   answer one numbered CQ
      seek     call CQ and work one reply
      cq       send one CQ
      report   send one signal report
      roger    send one roger report
      rr73     send RR73
      goodbye  send 73
      help     list these commands
    COMMANDS
  end

  it 'opens on the station, mode and audio frequency from the profile' do
    profile = Jugo::Profile.new(
      call: '2E0IHM',
      grid: 'IO90',
      source: 'plughw:9,1',
      sink: 'plughw:9,2',
      mode: :ft4,
      frequency: 1200
    )

    console.boot(profile, clock: clock, encoder: FakeEncoder.new(clock: clock), audio_source: :source, audio_sink: FakeAudioSink.new(clock: clock))

    expect(console.status).to eq("2E0IHM IO90\nFT4 even 1200 Hz\nRX plughw:9,1\nTX plughw:9,2")
    expect(console.heard).to eq({})
    expect(console.instance_variable_get(:@rx).slot_duration).to eq(7.5)

    slot = console.instance_variable_get(:@tx).transmit('CQ 2E0IHM IO90', frequency: 1200, parity: :even)

    expect(slot.duration).to eq(7.5)
  end

  it 'opens the sound cards named by the profile' do
    profile = Jugo::Profile.new(
      call: '2E0IHM',
      grid: 'IO90',
      source: 'plughw:9,1',
      sink: 'plughw:9,2',
      mode: :ft8,
      frequency: 1500
    )

    console.boot(profile, clock: clock, encoder: FakeEncoder.new(clock: clock))

    expect(console.instance_variable_get(:@audio_source).instance_variable_get(:@device)).to eq('plughw:9,1')
    expect(console.instance_variable_get(:@audio_sink).instance_variable_get(:@device)).to eq('plughw:9,2')
  end

  it 'names the sound cards in the status after booting' do
    profile = Jugo::Profile.new(
      call: '2E0IHM',
      grid: 'IO90',
      source: 'plughw:9,1',
      sink: 'plughw:9,2',
      mode: :ft8,
      frequency: 1500
    )

    console.boot(profile, clock: clock, encoder: FakeEncoder.new(clock: clock))

    expect(console.status).to eq("2E0IHM IO90\nFT8 even 1500 Hz\nRX plughw:9,1\nTX plughw:9,2")
  end
end

class RecordingTransmitter
  attr_reader :sent

  def initialize
    @sent = []
  end

  def transmit(text, frequency:, parity: nil, slot: nil)
    @sent << { text: text, frequency: frequency, parity: parity }
    Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 30))
  end
end

class QuietReceiver
  def initialize(decodes = [])
    @decodes = decodes
  end

  def listen(_slot = nil)
    Jugo::Reception.new(slot: Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 45)), decodes: @decodes)
  end
end
