module Chargeable
  module Checkout
    HostedSession = Data.define(:id, :customer_reference, :price_reference, :provider, :mode, :account_key, :request_id, :url) do
      def status = :pending
      def simulated = false
    end
  end
end
