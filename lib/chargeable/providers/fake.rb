require "securerandom"

module Chargeable
  module Providers
    class Fake < Provider
      def capabilities
        [:checkout].freeze
      end

      def create_checkout(customer_reference:, price_reference:)
        raise ArgumentError, "Customer reference is required" if customer_reference.to_s.strip.empty?
        raise ArgumentError, "Price reference is required" if price_reference.to_s.strip.empty?

        Chargeable::Checkout::Session.new(
          id: "fake_#{SecureRandom.uuid}",
          customer_reference: customer_reference,
          price_reference: price_reference,
          simulated: true
        )
      end
    end
  end
end
