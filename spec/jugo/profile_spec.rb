require 'tmpdir'

RSpec.describe Jugo::Profile do
  it 'reads the station for a machine' do
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, 'goblin.rb'), <<~RUBY)
        Jugo::Profile.new(
          call: '2E0IHM',
          grid: 'IO90',
          source: 'plughw:1,0',
          sink: 'plughw:2,0',
          mode: :ft4,
          frequency: 1200
        )
      RUBY

      profile = described_class.for_host('Goblin.local', directory: directory)

      expect(profile.call).to eq('2E0IHM')
      expect(profile.grid).to eq('IO90')
      expect(profile.source).to eq('plughw:1,0')
      expect(profile.sink).to eq('plughw:2,0')
      expect(profile.mode).to eq(:ft4)
      expect(profile.frequency).to eq(1200)
    end
  end

  it 'does not invent a profile for an unknown machine' do
    Dir.mktmpdir do |directory|
      expect { described_class.for_host('nixos', directory: directory) }
        .to raise_error(ArgumentError, 'no profile for nixos')
    end
  end
end
