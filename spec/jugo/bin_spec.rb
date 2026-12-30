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

  def run_jugo(directory, host, input)
    IO.popen(ENV.to_h.merge('JUGO_HOST' => host, 'JUGO_PROFILES' => directory), script, 'r+') do |io|
      io.write(input)
      io.close_write
      io.read
    end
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

  it 'does not start when the machine has no profile' do
    Dir.mktmpdir do |directory|
      output = IO.popen(ENV.to_h.merge('JUGO_HOST' => 'nixos', 'JUGO_PROFILES' => directory), script, err: [:child, :out], &:read)

      expect($?).not_to be_success
      expect(output).to include('no profile for nixos')
      expect(output).not_to include('pry(main)')
    end
  end
end
