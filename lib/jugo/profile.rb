module Jugo
  class Profile < Data.define(:call, :grid, :source, :sink, :mode, :frequency)
    def self.for_host(name, directory:)
      short = name.to_s.split('.').first.downcase
      path = File.join(directory, "#{short}.rb")
      raise ArgumentError, "no profile for #{short}" unless File.file?(path)

      Module.new.module_eval(File.read(path), path)
    end

    def self.default
      new(call: '2E0IHM', grid: 'IO90', source: nil, sink: nil, mode: :ft8, frequency: 1500)
    end
  end
end
