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

    it 'receives the slot it is given, not the next one' do
      slot = Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 45))

      reception = receiver.listen(slot)

      expect(clock.waits).to eq([slot.start])
      expect(audio_source.slots).to eq([slot])
      expect(reception.slot).to eq(slot)
    end

    it 'records nothing when the given slot has already been missed' do
      slot = Jugo::Slot.new(start: clock.now - 1)

      expect { receiver.listen(slot) }.to raise_error(Jugo::Receiver::MissedSlot)
      expect(audio_source.slots).to be_empty
      expect(clock.waits).to eq([])
    end

    context 'when the clock wakes at the tolerance limit for the given slot' do
      let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22), wake_offsets: [0.25]) }
      let(:slot) { Jugo::Slot.new(start: next_slot_start) }

      it 'records the slot' do
        expect(receiver.listen(slot).slot).to eq(slot)
        expect(audio_source.slots).to eq([slot])
      end
    end

    context 'when the clock wakes beyond the tolerance for the given slot' do
      let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22), wake_offsets: [0.251]) }
      let(:slot) { Jugo::Slot.new(start: next_slot_start) }

      it 'records nothing and does not choose a later slot' do
        expect { receiver.listen(slot) }.to raise_error(Jugo::Receiver::MissedSlot)
        expect(audio_source.slots).to be_empty
        expect(clock.waits).to eq([slot.start])
      end
    end

    context 'when the slot contains no signals' do
      subject(:receiver) do
        described_class.new(clock: clock, audio_source: audio_source, decoder: decoder)
      end

      let(:decoder) { Class.new { def decode(_recording) = [] }.new }

      it 'names the slot of the reception' do
        reception = receiver.listen

        expect(reception.slot).to eq(Jugo::Slot.new(start: next_slot_start))
        expect(reception.decodes).to be_empty
      end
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

  describe 'in FT4 mode' do
    subject(:receiver) { described_class.new(clock: clock, audio_source: audio_source, mode: :ft4) }

    let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22)) }
    let(:audio_source) { FixtureAudioSource.new(recording, clock: clock) }
    let(:recording) { File.expand_path('../fixtures/ft4/cq_1500hz_snr-08.wav', __dir__) }
    let(:next_slot_start) { Time.utc(2019, 11, 11, 11, 1, 22, 500_000) }
    let(:slot) { Jugo::Slot.new(start: next_slot_start, duration: 7.5) }

    it 'waits for the start of the next 7.5 second slot' do
      receiver.listen

      expect(clock.waits).to eq([next_slot_start])
    end

    it 'captures the audio of that 7.5 second slot once, after the slot has started' do
      receiver.listen

      expect(audio_source.slots).to eq([slot])
      expect(audio_source.captured_at).to eq([next_slot_start])
    end

    it 'returns the FT4 message that WSJT-X decoded from the recording' do
      decodes = receiver.listen

      expect(decodes.map { |decode| decode.message.text }).to eq(['CQ 2E0IHM IO90'])
    end

    it 'places the message within 3 Hz of the frequency WSJT-X reported' do
      expect(receiver.listen.first.frequency).to be_within(3).of(1500)
    end

    it 'attributes each decode to the 7.5 second slot that was captured' do
      expect(receiver.listen.map(&:slot)).to eq([slot])
    end

    it 'reports the parity of the 7.5 second slot' do
      expect(receiver.listen.first.slot.parity).to eq(:odd)
    end

    it 'rejects a mode that is neither ft8 nor ft4' do
      expect { described_class.new(audio_source: audio_source, mode: :ft2) }.to raise_error(ArgumentError)
    end
  end
end
