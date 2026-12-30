require 'fileutils'
require 'tmpdir'

RSpec.describe Jugo::Encoder do
  subject(:encoder) { described_class.new }

  let(:workspace) { Dir.mktmpdir }
  let(:path) { File.join(workspace, 'tx.wav') }
  let(:message) { Jugo::Message.encode('CQ 2E0IHM IO90') }
  let(:samples) { File.binread(path)[44..].unpack('s<*') }

  after { FileUtils.remove_entry(workspace) }

  describe '#encode' do
    it 'writes audio that decodes to the message' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(Jugo::Decoder.new.decode(path).map(&:message)).to eq([message])
    end

    it 'places the message at the requested frequency' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(Jugo::Decoder.new.decode(path).first.frequency).to be_within(3).of(1500)
    end

    it 'writes 14 seconds of 12 kHz mono 16 bit audio' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(File.size(path)).to eq(44 + 14 * 12_000 * 2)
    end

    it 'leaves the first half second silent' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(samples.first(6000)).to all(eq(0))
    end

    it 'leaves the last half second silent' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(samples.last(6000)).to all(eq(0))
    end

    it 'scales the peak amplitude to the level' do
      encoder.encode(message, frequency: 1500, path: path, level: 0.25)

      expect(samples.map(&:abs).max).to be_within(0.01 * 32_768).of(0.25 * 32_768)
    end

    it 'defaults to a peak amplitude of at most a quarter of full scale' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(samples.map(&:abs).max).to be <= 0.25 * 32_768
    end

    it 'rejects a level above full scale' do
      expect { encoder.encode(message, frequency: 1500, path: path, level: 1.5) }
        .to raise_error(ArgumentError)
    end

    it 'raises WriteError when the file cannot be written' do
      expect { encoder.encode(message, frequency: 1500, path: File.join(workspace, 'missing', 'tx.wav')) }
        .to raise_error(Jugo::Encoder::WriteError)
    end
  end

  describe 'in FT4 mode' do
    subject(:encoder) { described_class.new(mode: :ft4) }

    it 'writes audio that the FT4 decoder decodes to the message' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(Jugo::Decoder.new(mode: :ft4).decode(path).map(&:message)).to eq([message])
    end

    it 'places the message at the requested frequency' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(Jugo::Decoder.new(mode: :ft4).decode(path).first.frequency).to be_within(3).of(1500)
    end

    it 'writes 6.5 seconds of 12 kHz mono 16 bit audio' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(File.size(path)).to eq(44 + (6.5 * 12_000 * 2))
    end

    it 'leaves the first half second silent' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(samples.first(6000)).to all(eq(0))
    end

    it 'leaves the last half second silent' do
      encoder.encode(message, frequency: 1500, path: path)

      expect(samples.last(6000)).to all(eq(0))
    end

    it 'scales the peak amplitude to the level' do
      encoder.encode(message, frequency: 1500, path: path, level: 0.25)

      expect(samples.map(&:abs).max).to be_within(0.01 * 32_768).of(0.25 * 32_768)
    end

    it 'rejects a mode that is neither ft8 nor ft4' do
      expect { described_class.new(mode: :ft2) }.to raise_error(ArgumentError, /ft8, ft4/)
    end
  end
end
