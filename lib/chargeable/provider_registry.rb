module Chargeable
  class ProviderRegistry
    def initialize
      @providers = {}
    end

    def register(name, provider)
      raise ArgumentError, "Provider must subclass Chargeable::Provider" unless provider.is_a?(Class) && provider < Provider
      key = name.to_sym
      existing = @providers[key]
      raise DuplicateProviderError, key.to_s if existing && existing != provider

      @providers[key] = provider
    end

    def fetch(name)
      @providers.fetch(name.to_sym) { raise UnknownProviderError, name.to_s }
    end
  end
end
