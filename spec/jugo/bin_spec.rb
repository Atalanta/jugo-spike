require 'tmpdir'

RSpec.describe 'bin/jugo' do
  let(:script) { File.expand_path('../../bin/jugo', __dir__) }

  def write_profile(directory, name)
    File.write(File.join(directory, "#{name}.rb"), <<~RUBY)
      Jugo::Profile.new(
        call: '2E0IHM',
        grid: 'IO90',
        source: 'plughw:9,1',
        sink: 'plughw:9,2',
        mode: :ft4,
        frequency: 1200
      )
    RUBY
  end

  def run_jugo(directory, host, input, extra = {})
    IO.popen(ENV.to_h.merge('JUGO_HOST' => host, 'JUGO_PROFILES' => directory).merge(extra), script, 'r+') do |io|
      io.write(input)
      io.close_write
      io.read
    end
  end

  def write_arecord(directory, listing)
    path = File.join(directory, 'arecord')
    File.write(path, "#!/bin/sh\ncat <<'END'\n#{listing.chomp}\nEND\n")
    File.chmod(0o755, path)
    path
  end

  it 'starts Pry on the profile for this machine' do
    Dir.mktmpdir do |directory|
      write_profile(directory, 'goblin')

      output = run_jugo(directory, 'goblin', "status\nhelp\nexit\n")

      expect(output).to include('pry(main)>')
      expect(output).to include('2E0IHM IO90')
      expect(output).to include('FT4 even 1200 Hz')
      expect(output).to include('switch to FT4')
      expect(output).not_to include('Show a list of commands')
    end
  end

  it 'starts from arecord -l when this machine has no profile' do
    listing = <<~LISTING
      card 0: PCH [HDA Intel PCH], device 0: ALC255 Analog [ALC255 Analog]
      card 1: CODEC [USB Audio CODEC], device 0: USB Audio [USB Audio]
    LISTING

    Dir.mktmpdir do |directory|
      arecord = write_arecord(directory, listing)

      output = run_jugo(directory, 'clove', "status\nexit\n", 'JUGO_ARECORD' => arecord)

      expect(output).to include('pry(main)>')
      expect(output).to include('2E0IHM IO90')
      expect(output).to include('FT8 even 1500 Hz')
      expect(output).to include('RX plughw:1,0')
      expect(output).to include('TX plughw:1,0')
    end
  end

  it 'does not start when arecord -l names no capture card' do
    Dir.mktmpdir do |directory|
      arecord = write_arecord(directory, "**** List of CAPTURE Hardware Devices ****\n")
      output = IO.popen(
        ENV.to_h.merge('JUGO_HOST' => 'nixos', 'JUGO_PROFILES' => directory, 'JUGO_ARECORD' => arecord),
        script,
        err: [:child, :out],
        &:read
      )

      expect($?).not_to be_success
      expect(output).to include('no capture card')
      expect(output).not_to include('pry(main)')
    end
  end
end
