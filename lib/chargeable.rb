require "chargeable/version"
require "chargeable/errors"
require "chargeable/checkout/session"
require "chargeable/provider"
require "chargeable/provider_registry"
require "chargeable/providers/fake"
require "chargeable/engine"

module Chargeable
  def self.providers
    @providers ||= ProviderRegistry.new.tap do |registry|
      registry.register(:fake, Providers::Fake)
    end
  end
end
