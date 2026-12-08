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

# Redirect only the test transport to an independent TLS service; retain the real HTTP client.
factory = Object.new
def factory.new(host, port)
  raise "Unexpected provider endpoint" unless host == "test-api.creem.io" && port == 443

  Net::HTTP.new("127.0.0.1", 39178, nil).tap do |http|
    http.ca_file = ENV.fetch("CREEM_EMULATOR_CERT")
  end
end
client = Chargeable::Creem::Client.new(api_key: "offline-test", mode: :test, http_factory: factory)
adapter = Chargeable::Creem::Adapter.new(client: client, account_key: SandboxBilling::ACCOUNT_KEY, webhook_secret: "offline-secret")
SandboxBilling.define_singleton_method(:adapter) { adapter }

# Preserve and assert the real controller redirect before replacing its destination.
# This wrapper is available only in the isolated acceptance Rack entrypoint.
run lambda { |env|
  if env["PATH_INFO"] == "/__offline_hosted_checkout" && env["REQUEST_METHOD"] == "GET"
    next [200, { "content-type" => "text/html; charset=utf-8" }, ["<h1>Offline hosted checkout fixture</h1>"]]
  end

  status, headers, body = Rails.application.call(env)
  location = headers["location"] || headers["Location"]
  if location && location.match?(%r{\A(?:https?:)?//}i) && !location.start_with?(ENV.fetch("PLAYGROUND_ACCEPTANCE_URL") + "/")
    unless env["PATH_INFO"] == "/sandbox/checkout" && env["REQUEST_METHOD"] == "POST" &&
           status == 303 && location == "https://checkout.creem.io/ch_test"
      body.close if body.respond_to?(:close)
      next [502, { "content-type" => "text/plain" }, ["Unexpected external redirect in offline acceptance"]]
    end
    headers = headers.dup
    headers.delete("Location")
    headers["location"] = "/__offline_hosted_checkout"
    headers["x-offline-original-location"] = location
  end
  [status, headers, body]
}
