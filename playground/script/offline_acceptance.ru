abort "Offline acceptance requires an isolated test environment" unless ENV["RAILS_ENV"] == "test" && ENV["PLAYGROUND_BROWSER_ACCEPTANCE"] == "1"
abort "Missing isolated database" if ENV["PLAYGROUND_ACCEPTANCE_DB"].to_s.empty?

ENV.update(
  "CREEM_SANDBOX" => "1", "CREEM_API_KEY" => "offline-test", "CREEM_WEBHOOK_SECRET" => "offline-secret",
  "CREEM_PRODUCT_ID" => "prod_test", "CREEM_AMOUNT_MINOR" => "1000", "CREEM_CURRENCY" => "EUR",
  "PLAYGROUND_PASSWORD" => "offline-password-123"
)
ENV.delete("DATABASE_URL")
require_relative "../config/environment"

ActiveRecord::Migration.verbose = false
ActiveRecord::MigrationContext.new(Rails.root.join("../db/migrate").to_s).migrate
SandboxBilling.prepare!

client = Chargeable::Creem::Client.new(api_key: "offline-test", mode: :test)
def client.create_checkout(product_id:, request_id:, customer_id: nil)
  raise "Unexpected offline checkout request" unless product_id == "prod_test" && request_id && customer_id.nil?

  { "id" => "ch_test", "mode" => "test", "status" => "pending", "checkout_url" => "https://checkout.creem.io/ch_test" }
end
adapter = Chargeable::Creem::Adapter.new(client: client, account_key: SandboxBilling::ACCOUNT_KEY, webhook_secret: "offline-secret")
SandboxBilling.define_singleton_method(:adapter) { adapter }

run Rails.application
