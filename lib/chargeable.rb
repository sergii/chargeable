require "chargeable/version"
require "chargeable/errors"
require "chargeable/checkout/session"
require "chargeable/checkout/hosted_session"
require "chargeable/checkout/create"
require "chargeable/checkout/correlate"
require "chargeable/webhooks/event"
require "chargeable/webhooks/receive"
require "chargeable/subscriptions/lifecycle"
require "chargeable/subscriptions/schedule"
require "chargeable/subscriptions/management"
require "chargeable/payments/reconcile"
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
