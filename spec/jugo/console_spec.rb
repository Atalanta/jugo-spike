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
end
