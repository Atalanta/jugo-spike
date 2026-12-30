require 'support/decoding_audio_sink'
require 'support/fake_audio_sink'
require 'support/fake_clock'
require 'support/fake_encoder'

RSpec.describe Jugo::Transmitter do
  subject(:transmitter) { described_class.new(audio_sink: sink, clock: clock, encoder: encoder) }

  let(:now) { Time.utc(2019, 11, 11, 11, 1, 22) }
  let(:wake_offsets) { [] }
  let(:encoding_duration) { 0 }
  let(:clock) { FakeClock.new(now, wake_offsets: wake_offsets) }
  let(:encoder) { FakeEncoder.new(clock: clock, duration: encoding_duration) }
  let(:sink) { FakeAudioSink.new(clock: clock) }
  let(:text) { 'CQ 2E0IHM IO90' }
  let(:even_slot_start) { Time.utc(2019, 11, 11, 11, 1, 30) }
  let(:odd_slot_start) { Time.utc(2019, 11, 11, 11, 1, 45) }

  def transmit(parity: :even)
    transmitter.transmit(text, frequency: 1500, parity: parity)
  end

  it 'requires an audio sink' do
    expect { described_class.new }.to raise_error(ArgumentError)
  end

  describe '#transmit' do
    it 'encodes the text at the requested frequency' do
      transmit

      expect(encoder.encoded.map { |message, frequency, _| [message.text, frequency] }).to eq([[text, 1500]])
    end

    it 'encodes before waiting for the slot' do
      transmit

      expect(encoder.waits_when_encoding).to eq([0])
    end

    it 'waits for the start of the next even slot' do
      transmit(parity: :even)

      expect(clock.waits).to eq([even_slot_start])
    end

    it 'waits for the start of the next odd slot' do
      transmit(parity: :odd)

      expect(clock.waits).to eq([odd_slot_start])
    end

    context 'when the time is exactly the start of an even slot' do
      let(:now) { even_slot_start }

      it 'chooses the following even slot and not the slot that has started' do
        transmit(parity: :even)

        expect(clock.waits).to eq([Time.utc(2019, 11, 11, 11, 2, 0)])
      end
    end

    it 'plays the encoded file once, at the start of the slot' do
      transmit

      expect(sink.played.map { |played| played[:at] }).to eq([even_slot_start])
    end

    it 'plays a file that exists' do
      transmit

      expect(sink.played.map { |played| played[:existed] }).to eq([true])
    end

    it 'removes the file afterwards' do
      transmit

      expect(File.exist?(sink.played.first[:path])).to be(false)
    end

    it 'returns the slot it transmitted in' do
      expect(transmit).to eq(Jugo::Slot.new(start: even_slot_start))
    end

    it 'plays into the slot it is given, rather than choosing one' do
      slot = Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 2, 0))

      transmitted = transmitter.transmit(text, frequency: 1500, slot: slot)

      expect(transmitted).to eq(slot)
      expect(clock.waits).to eq([slot.start])
      expect(sink.played.map { |played| played[:at] }).to eq([slot.start])
    end

    it 'raises MissedSlot and plays nothing when the given slot has already been missed' do
      slot = Jugo::Slot.new(start: now - 1)

      expect { transmitter.transmit(text, frequency: 1500, slot: slot) }
        .to raise_error(Jugo::Transmitter::MissedSlot)
      expect(sink.played).to be_empty
      expect(clock.waits).to eq([])
    end

    it 'raises EncodeError for text that is too long, before encoding or waiting' do
      expect { transmitter.transmit('THIS TEXT IS FAR TOO LONG FOR FT8', frequency: 1500, parity: :even) }
        .to raise_error(Jugo::Message::EncodeError)
      expect([encoder.encoded, clock.waits, sink.played]).to eq([[], [], []])
    end
  end

  describe 'timing' do
    context 'when the clock wakes exactly at the tolerance limit' do
      let(:wake_offsets) { [0.25] }

      it 'plays' do
        transmit

        expect(sink.played.size).to eq(1)
      end
    end

    context 'when the clock wakes beyond the tolerance' do
      let(:wake_offsets) { [0.251] }

      it 'raises MissedSlot and plays nothing' do
        expect { transmit }.to raise_error(Jugo::Transmitter::MissedSlot)
        expect(sink.played).to be_empty
      end

      it 'removes the encoded file' do
        expect { transmit }.to raise_error(Jugo::Transmitter::MissedSlot)
        expect(File.exist?(encoder.encoded.first.last)).to be(false)
      end
    end

    context 'when the clock wakes before the slot starts' do
      let(:wake_offsets) { [-0.1] }

      it 'waits again and never plays early' do
        transmit

        expect(sink.played.map { |played| played[:at] }).to eq([even_slot_start])
      end
    end

    context 'when encoding takes less time than remains before the slot' do
      let(:encoding_duration) { 3 }

      it 'still plays at the start of the slot' do
        transmit

        expect(sink.played.map { |played| played[:at] }).to eq([even_slot_start])
      end
    end

    context 'when encoding takes the clock past the selected slot' do
      let(:encoding_duration) { 40 }

      it 'raises MissedSlot, plays nothing and does not choose a later slot' do
        expect { transmit }.to raise_error(Jugo::Transmitter::MissedSlot)
        expect(sink.played).to be_empty
        expect(clock.waits - [even_slot_start]).to be_empty
      end
    end

    context 'when a longer tolerance is configured' do
      subject(:transmitter) do
        described_class.new(audio_sink: sink, clock: clock, encoder: encoder, tolerance: 1.0)
      end

      let(:wake_offsets) { [0.9] }

      it 'plays within that tolerance' do
        transmit

        expect(sink.played.size).to eq(1)
      end
    end
  end

  describe 'in FT4 mode' do
    subject(:transmitter) { described_class.new(audio_sink: sink, clock: clock, mode: :ft4) }

    let(:clock) { FakeClock.new(Time.utc(2019, 11, 11, 11, 1, 22), wake_offsets: wake_offsets) }
    let(:wake_offsets) { [] }
    let(:sink) { DecodingAudioSink.new(clock: clock, decoder: Jugo::Decoder.new(mode: :ft4)) }
    let(:odd_slot_start) { Time.utc(2019, 11, 11, 11, 1, 22, 500_000) }
    let(:even_slot_start) { Time.utc(2019, 11, 11, 11, 1, 30) }

    def transmit(parity)
      transmitter.transmit('CQ 2E0IHM IO90', frequency: 1500, parity: parity)
    end

    it 'waits for the start of the next odd 7.5 second slot' do
      transmit(:odd)

      expect(clock.waits).to eq([odd_slot_start])
    end

    it 'waits for the start of the next even 7.5 second slot' do
      transmit(:even)

      expect(clock.waits).to eq([even_slot_start])
    end

    it 'plays once, at the start of the slot' do
      transmit(:odd)

      expect(sink.played.map { |played| played[:at] }).to eq([odd_slot_start])
    end

    it 'plays audio that the FT4 decoder decodes to the message' do
      transmit(:odd)

      expect(sink.played.first[:decodes].map { |decode| decode.message.text }).to eq(['CQ 2E0IHM IO90'])
    end

    it 'plays the message at the requested frequency' do
      transmit(:odd)

      expect(sink.played.first[:decodes].first.frequency).to be_within(3).of(1500)
    end

    it 'returns the 7.5 second slot it transmitted in' do
      expect(transmit(:odd)).to eq(Jugo::Slot.new(start: odd_slot_start, duration: 7.5))
    end

    context 'when the clock wakes beyond the tolerance' do
      let(:wake_offsets) { [0.3] }

      it 'raises MissedSlot and plays nothing' do
        expect { transmit(:odd) }.to raise_error(Jugo::Transmitter::MissedSlot)
        expect(sink.played).to be_empty
      end
    end

    it 'rejects a mode that is neither ft8 nor ft4' do
      expect { described_class.new(audio_sink: sink, mode: :ft2) }.to raise_error(ArgumentError)
    end
  end
end
