class SandboxBilling
  ACCOUNT_KEY = "playground"
  CUSTOMER_REFERENCE = "playground-account"
  PRICE_KEY = "sandbox-monthly"

  def self.enabled?
    ENV["CREEM_SANDBOX"] == "1" && (Rails.env.development? || Rails.env.test?)
  end

  def self.configuration
    raise Chargeable::Error, "Sandbox is disabled" unless enabled?

    values = %w[CREEM_API_KEY CREEM_WEBHOOK_SECRET CREEM_PRODUCT_ID CREEM_AMOUNT_MINOR CREEM_CURRENCY PLAYGROUND_PASSWORD].to_h do |key|
      value = ENV[key]
      raise Chargeable::Error, "Missing sandbox configuration: #{key}" if value.to_s.strip.empty?
      [key, value]
    end
    unless values["PLAYGROUND_PASSWORD"].bytesize >= 16 &&
           values["CREEM_AMOUNT_MINOR"].match?(/\A[1-9]\d{0,11}\z/) &&
           values["CREEM_CURRENCY"].match?(/\A[A-Z]{3}\z/)
      raise Chargeable::Error, "Invalid sandbox configuration"
    end
    values
  end

  def self.adapter
    values = configuration
    Chargeable::Creem::Adapter.new(
      client: Chargeable::Creem::Client.new(api_key: values.fetch("CREEM_API_KEY"), mode: :test),
      account_key: ACCOUNT_KEY,
      webhook_secret: values.fetch("CREEM_WEBHOOK_SECRET")
    )
  end

  def self.scope
    { provider: "creem", mode: "test", account_key: ACCOUNT_KEY }
  end

  def self.prepare!
    values = configuration
    Chargeable::ApplicationRecord.transaction do
      Chargeable::Customers::Identity.find_or_create_by!(reference: CUSTOMER_REFERENCE)
      product = Chargeable::Catalog::Product.find_or_create_by!(key: "sandbox-pro") { |row| row.name = "Sandbox Pro" }
      price = product.prices.find_or_create_by!(key: PRICE_KEY) do |row|
        row.amount_minor = Integer(values.fetch("CREEM_AMOUNT_MINOR"))
        row.currency = values.fetch("CREEM_CURRENCY")
        row.billing_interval = "month"
        row.interval_count = 1
      end
      unless price.amount_minor == Integer(values.fetch("CREEM_AMOUNT_MINOR")) &&
             price.currency == values.fetch("CREEM_CURRENCY") && price.billing_interval == "month" && price.interval_count == 1
        raise Chargeable::Error, "Local price conflicts with sandbox configuration"
      end
      mapping = price.provider_mappings.find_or_create_by!(**scope) do |row|
        row.external_kind = "product"
        row.external_id = values.fetch("CREEM_PRODUCT_ID")
      end
      unless mapping.external_kind == "product" && mapping.external_id == values.fetch("CREEM_PRODUCT_ID")
        raise Chargeable::Error, "Local product mapping conflicts with sandbox configuration"
      end
    end
  end

  def self.checkout(request_id:)
    Chargeable::Checkout.create(customer_reference: CUSTOMER_REFERENCE, price_key: PRICE_KEY, adapter: adapter, request_id: request_id)
  end

  def self.process(receipt:, using: adapter)
    case receipt.event_type
    when "checkout.completed"
      attempt = Chargeable::Checkout.correlate(receipt: receipt, adapter: using)
      Chargeable::Subscriptions.register(attempt: attempt, adapter: using)
    when "subscription.paid", "subscription.canceled"
      Chargeable::Subscriptions.apply(receipt: receipt, adapter: using)
    end
  end
end
