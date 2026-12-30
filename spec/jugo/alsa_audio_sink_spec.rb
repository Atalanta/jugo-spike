require 'fileutils'
require 'tmpdir'

RSpec.describe Jugo::AlsaAudioSink do
  subject(:sink) { described_class.new(device: 'plughw:0,0', player: player) }

  let(:workspace) { Dir.mktmpdir }
  let(:recording) { File.join(workspace, 'tx.wav') }
  let(:arguments_file) { File.join(workspace, 'arguments') }
  let(:finished_file) { File.join(workspace, 'finished') }
  let(:player) { write_player("printf '%s\\n' \"$@\" > #{arguments_file}") }
  let(:player_arguments) { File.readlines(arguments_file, chomp: true) }

  after { FileUtils.remove_entry(workspace) }

  def write_player(body)
    File.join(workspace, "player#{Dir.children(workspace).size}").tap do |path|
      File.write(path, "#!/bin/sh\n#{body}\n")
      File.chmod(0o755, path)
    end
  end

  describe '#play' do
    it 'plays the file on the device with aplay arguments' do
      sink.play(recording)

      expect(player_arguments).to eq(['-q', '-D', 'plughw:0,0', recording])
    end

    it 'requires a device, so that a transmission never goes to the system default by accident' do
      expect { described_class.new(player: player) }.to raise_error(ArgumentError)
    end

    it 'returns only when the player has finished' do
      slow = described_class.new(device: 'plughw:0,0', player: write_player("sleep 0.3\ntouch #{finished_file}"))

      slow.play(recording)

      expect(File.exist?(finished_file)).to be(true)
    end

    it 'raises PlaybackError when the player fails' do
      failing = described_class.new(device: 'plughw:0,0', player: write_player('exit 1'))

      expect { failing.play(recording) }.to raise_error(Jugo::AlsaAudioSink::PlaybackError)
    end

    it 'raises PlaybackError when the player cannot be run' do
      missing = described_class.new(device: 'plughw:0,0', player: File.join(workspace, 'no-such-player'))

      expect { missing.play(recording) }.to raise_error(Jugo::AlsaAudioSink::PlaybackError)
    end
  end
end
