# This harness is available only in the isolated browser acceptance environment.
class MonoOfflineBilling
  ACCOUNT_KEY = "mono-offline"
  CUSTOMER_REFERENCE = "mono-offline-account"
  PRICES = { "once" => "mono-once", "monthly" => "mono-monthly" }.freeze

  def self.enabled?
    Rails.env.test? && ENV["PLAYGROUND_BROWSER_ACCEPTANCE"] == "1" && !@adapter.nil?
  end

  def self.configure!(adapter)
    raise "Offline environment required" unless Rails.env.test? && ENV["PLAYGROUND_BROWSER_ACCEPTANCE"] == "1"
    @adapter = adapter
    Chargeable::Customers::Identity.create!(reference: CUSTOMER_REFERENCE)
    product = Chargeable::Catalog::Product.create!(key: "mono-offline", name: "Mono offline")
    product.prices.create!(key: PRICES.fetch("once"), amount_minor: 4200, currency: "UAH")
    product.prices.create!(key: PRICES.fetch("monthly"), amount_minor: 4200, currency: "UAH",
      billing_interval: "month", interval_count: 1)
  end

  def self.adapter
    raise Chargeable::Error, "Offline harness disabled" unless enabled?
    @adapter
  end

  def self.attempts
    Chargeable::Checkout::Attempt.where(provider: "mono", mode: "test", account_key: ACCOUNT_KEY)
  end

  def self.receipts
    Chargeable::Webhooks::Receipt.where(provider: "mono", mode: "test", account_key: ACCOUNT_KEY)
  end

  def self.checkout(kind:, request_id:)
    Chargeable::Checkout.create(customer_reference: CUSTOMER_REFERENCE, price_key: PRICES.fetch(kind),
      adapter: adapter, request_id: request_id)
  end
end
