module Messaging
  module Registry
    class << self
      def register(key, adapter_class)
        providers[key.to_s] = adapter_class
      end

      def for(provider)
        klass = providers[provider.to_s]
        raise UnknownProviderError, "Unknown messaging provider: #{provider.inspect}" unless klass

        klass.new
      end

      def providers
        @providers ||= {}
      end
    end
  end
end
