require 'tmpdir'
require 'fileutils'

RSpec.describe Jugo::AlsaAudioSource do
  subject(:source) { described_class.new(device: 'hw:1,0', recorder: recorder) }

  let(:workspace) { Dir.mktmpdir }
  let(:recording) { File.join(ENV.fetch('JUGO_FT8_TEST_WAVS'), '191111_110130.wav') }
  let(:arguments_file) { File.join(workspace, 'arguments') }
  let(:recorder) { write_recorder("printf '%s\\n' \"$@\" > #{arguments_file}\ncp #{recording} \"$last\"") }
  let(:slot) { Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 30)) }
  let(:recorder_arguments) { File.readlines(arguments_file, chomp: true) }

  after { FileUtils.remove_entry(workspace) }

  def write_recorder(body)
    File.join(workspace, "recorder#{Dir.children(workspace).size}").tap do |path|
      File.write(path, "#!/bin/sh\nfor last; do :; done\n#{body}\n")
      File.chmod(0o755, path)
    end
  end

  describe '#capture' do
    it 'records 14.6 seconds of 12 kHz mono 16 bit audio from the device' do
      source.capture(slot) { |_| }

      expect(recorder_arguments[0...-1]).to eq(
        %w[-q -D hw:1,0 -t wav -f S16_LE -r 12000 -c 1 --samples=175200]
      )
    end

    it 'records 7.1 seconds for a 7.5 second slot' do
      source.capture(Jugo::Slot.new(start: Time.utc(2019, 11, 11, 11, 1, 22, 500_000), duration: 7.5)) { |_| }

      expect(recorder_arguments[0...-1]).to eq(
        %w[-q -D hw:1,0 -t wav -f S16_LE -r 12000 -c 1 --samples=85200]
      )
    end

    it 'uses the default device unless another is given' do
      described_class.new(recorder: recorder).capture(slot) { |_| }

      expect(recorder_arguments).to include('default')
    end

    it 'records into a file named for the start of the slot' do
      source.capture(slot) { |_| }

      expect(recorder_arguments.last).to end_with('/20191111T110130Z.wav')
    end

    it 'yields the recording and returns the value of the block' do
      result = source.capture(slot) { |path| File.binread(path) == File.binread(recording) }

      expect(result).to be(true)
    end

    it 'removes the recording after the block' do
      recorded = nil
      source.capture(slot) { |path| recorded = path }

      expect(File.exist?(recorded)).to be(false)
    end

    it 'removes the recording when the block raises' do
      recorded = nil
      failing_block = proc do |path|
        recorded = path
        raise 'boom'
      end

      expect { source.capture(slot, &failing_block) }.to raise_error('boom')

      expect(File.exist?(recorded)).to be(false)
    end

    it 'raises CaptureError when the recorder fails' do
      failing = described_class.new(recorder: write_recorder('exit 1'))

      expect { failing.capture(slot) { |_| } }.to raise_error(Jugo::AlsaAudioSource::CaptureError)
    end
  end
end
