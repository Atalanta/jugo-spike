require 'support/noisy_recording'
require 'fileutils'
require 'tmpdir'

RSpec.describe Jugo::Ft8Library do
  subject(:library) { described_class.new(ENV.fetch('JUGO_FT8_LIB')) }

  let(:text) { 'CQ 2E0IHM IO90' }
  let(:payload) { ['00000020e7009d0f8488'].pack('H*') }

  describe '#pack' do
    it 'returns the 10 byte payload for the text' do
      expect(library.pack(text)).to eq(payload)
    end

    it 'raises PackError for text too long for an FT8 message' do
      expect { library.pack('THIS TEXT IS FAR TOO LONG FOR FT8') }
        .to raise_error(Jugo::Ft8Library::PackError)
    end
  end

  describe '#unpack' do
    it 'returns the text for the payload' do
      expect(library.unpack(payload)).to eq(text)
    end
  end

  describe '#decode_wav' do
    let(:recording) { File.join(ENV.fetch('JUGO_FT8_TEST_WAVS'), '191111_110130.wav') }
    let(:decodes) { library.decode_wav(recording) }
    let(:cq_r7iw) { decodes.find { |payload, _, _| library.unpack(payload) == 'CQ R7IW LN35' } }

    it 'returns the 10 byte payload of each decode' do
      expect(decodes.map(&:first)).to all(satisfy { |payload| payload.bytesize == 10 })
    end

    it 'returns the frequency in Hz of each decode' do
      expect(cq_r7iw[1]).to be_within(3).of(1291)
    end

    it 'returns the time offset in seconds of each decode as a float' do
      expect(cq_r7iw[2]).to be_a(Float)
    end

    it 'returns the signal to noise ratio of each decode in dB as a float' do
      expect(cq_r7iw[3]).to be_a(Float)
    end

    describe 'a recording of a known signal to noise ratio' do
      let(:message_text) { 'CQ 2E0IHM IO90' }

      [-18, -10, 0, 10].each do |snr|
        it "estimates #{snr} dB in a 2500 Hz bandwidth within 1 dB" do
          Dir.mktmpdir do |directory|
            path = File.join(directory, 'noisy.wav')
            NoisyRecording.write(text: message_text, frequency: 1503.7, snr: snr, path: path, seed: 1)
            decode = library.decode_wav(path).find { |payload, _, _, _| payload == library.pack(message_text) }

            expect(decode[3]).to be_within(1).of(snr)
          end
        end
      end
    end

    describe 'FT4 recordings made by the WSJT-X simulator' do
      let(:fixtures) { File.expand_path('../fixtures/ft4', __dir__) }
      let(:expected) do
        {
          'cq_1500hz_snr-08.wav' => ['CQ 2E0IHM IO90', 1500, -8],
          'reply_800hz_snr-14.wav' => ['G4ABC 2E0IHM -12', 800, -14],
          'rr73_2200hz_snr+00.wav' => ['G4ABC 2E0IHM RR73', 2200, 0]
        }
      end

      it 'decodes the message that WSJT-X decoded from each recording' do
        texts = expected.keys.map do |name|
          library.decode_wav(File.join(fixtures, name), protocol: :ft4).map { |payload, *| library.unpack(payload) }
        end

        expect(texts).to eq(expected.values.map { |text, _, _| [text] })
      end

      it 'places each message within 3 Hz of the frequency WSJT-X reported' do
        frequencies = expected.keys.map { |name| library.decode_wav(File.join(fixtures, name), protocol: :ft4).first[1] }

        expect(frequencies.zip(expected.values.map { |_, frequency, _| frequency }))
          .to all(satisfy { |actual, reported| (actual - reported).abs <= 3 })
      end

      it 'estimates an SNR within 3 dB of the simulator setting' do
        snrs = expected.keys.map { |name| library.decode_wav(File.join(fixtures, name), protocol: :ft4).first[3] }

        expect(snrs.zip(expected.values.map { |_, _, snr| snr }))
          .to all(satisfy { |actual, nominal| (actual - nominal).abs <= 3 })
      end

      it 'finds nothing in an FT4 recording when decoding FT8, the default' do
        expect(library.decode_wav(File.join(fixtures, 'cq_1500hz_snr-08.wav'))).to eq([])
      end

      it 'rejects a protocol that is neither ft8 nor ft4' do
        expect { library.decode_wav(File.join(fixtures, 'cq_1500hz_snr-08.wav'), protocol: :ft2) }
          .to raise_error(ArgumentError, /ft8, ft4/)
      end
    end

    it 'raises DecodeError for a recording that does not exist' do
      expect { library.decode_wav('/nonexistent.wav') }
        .to raise_error(Jugo::Ft8Library::DecodeError)
    end
  end

  describe '#synthesize_wav' do
    let(:directory) { Dir.mktmpdir }
    let(:path) { File.join(directory, 'tx.wav') }

    after { FileUtils.remove_entry(directory) }

    it 'writes an FT4 recording that decodes to the payload at the requested frequency' do
      library.synthesize_wav(payload, 1500, 0.2, path, protocol: :ft4)
      decode = library.decode_wav(path, protocol: :ft4).first

      expect([decode[0], decode[1]]).to match([payload, be_within(3).of(1500)])
    end

    it 'writes 6.5 seconds of 12 kHz mono 16 bit audio for FT4' do
      library.synthesize_wav(payload, 1500, 0.2, path, protocol: :ft4)

      expect(File.size(path)).to eq(44 + (6.5 * 12_000 * 2))
    end

    it 'writes an FT8 recording unless another protocol is given' do
      library.synthesize_wav(payload, 1500, 0.2, path)

      expect(library.decode_wav(path).map(&:first)).to eq([payload])
    end

    it 'rejects a protocol that is neither ft8 nor ft4' do
      expect { library.synthesize_wav(payload, 1500, 0.2, path, protocol: :ft2) }
        .to raise_error(ArgumentError, /ft8, ft4/)
    end
  end
end
