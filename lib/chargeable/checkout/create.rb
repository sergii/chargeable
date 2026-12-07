require "securerandom"

module Chargeable
  module Checkout
    def self.create(customer_reference:, price_key:, adapter:, request_id: SecureRandom.uuid)
      unless [customer_reference, price_key, request_id].all? { |value| value.is_a?(String) && !value.strip.empty? }
        raise ArgumentError, "Customer reference, price key and request ID are required"
      end
      unless adapter.is_a?(Chargeable::Provider) && adapter.supports?(:hosted_checkout)
        raise UnsupportedCapabilityError, "Hosted checkout is not supported"
      end

      price = Catalog::Price.find_by!(key: price_key)
      mapping = price.provider_mapping(provider: adapter.provider_key, mode: adapter.mode, account_key: adapter.account_key)

      adapter.create_hosted_checkout(
        customer_reference: customer_reference,
        price_reference: price.key,
        external_kind: mapping.external_kind,
        external_id: mapping.external_id,
        request_id: request_id
      )
    end
  end
end
