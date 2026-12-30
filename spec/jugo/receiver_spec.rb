require 'support/fake_clock'
require 'support/fixture_audio_source'

RSpec.describe Jugo::Receiver do
  subject(:receiver) do
    described_class.new(clock: clock, audio_source: audio_source, decoder: Jugo::Decoder.new)
  end

  let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22)) }
  let(:audio_source) { FixtureAudioSource.new(recording, clock: clock) }
  let(:recording) { File.join(ENV.fetch('JUGO_FT8_TEST_WAVS'), '191111_110130.wav') }
  let(:next_slot_start) { Time.utc(2019, 11, 11, 11, 1, 30) }

  describe '#listen' do
    it 'waits for the start of the next 15 second slot' do
      receiver.listen

      expect(clock.waits).to eq([next_slot_start])
    end

    it 'captures the audio of that slot once, after the slot has started' do
      receiver.listen

      expect(audio_source.slots.map(&:start)).to eq([next_slot_start])
      expect(audio_source.captured_at).to eq([next_slot_start])
    end

    it 'attributes each decode to the slot that was captured' do
      decodes = receiver.listen

      expect(decodes.map(&:slot).uniq).to eq([Jugo::Slot.new(start: next_slot_start)])
    end

    it 'returns the decodes of the captured audio' do
      decodes = receiver.listen

      expect(decodes.map { |decode| decode.message.text }).to contain_exactly(
        'CQ TA6CQ KN70', 'OH3NIV ZS6S -03', 'CQ R7IW LN35', 'CQ DX R6WA LN32'
      )
    end
  end

  describe 'default collaborators' do
    it 'needs only an audio source' do
      expect { described_class.new(audio_source: audio_source) }.not_to raise_error
    end

    it 'decodes with a Jugo::Decoder unless given another' do
      decodes = described_class.new(clock: clock, audio_source: audio_source).listen

      expect(decodes.map { |decode| decode.message.text }).to include('CQ R7IW LN35')
    end
  end
end
