module Jugo
  class Reception < Data.define(:slot, :decodes)
    include Enumerable

    def each(&block)
      decodes.each(&block)
    end

    def size
      decodes.size
    end
  end
end
