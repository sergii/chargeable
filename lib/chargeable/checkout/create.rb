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

      if Attempt.connection_pool.with_connection { |connection| connection.transaction_open? }
        raise TransactionOpenError, "Checkout must start outside an open database transaction"
      end

      identity = Customers::Identity.find_by!(reference: customer_reference)
      price = Catalog::Price.find_by!(key: price_key)
      scope = { provider: adapter.provider_key, mode: adapter.mode, account_key: adapter.account_key }
      mapping = price.provider_mapping(**scope)
      customer_mapping = identity.provider_mapping(**scope)

      begin
        attempt = Attempt.create!(
          **scope, identity: identity, price: price, request_id: request_id,
          external_kind: mapping.external_kind, external_id: mapping.external_id,
          external_customer_id: customer_mapping&.external_id,
          amount_minor: price.amount_minor, currency: price.currency,
          billing_interval: price.billing_interval, interval_count: price.interval_count
        )
      rescue ActiveRecord::RecordNotUnique
        raise DuplicateRequestError, "Checkout request already reserved", cause: nil
      end

      session = adapter.create_hosted_checkout(
        customer_reference: customer_reference,
        price_reference: price.key,
        external_kind: mapping.external_kind,
        external_id: mapping.external_id,
        request_id: request_id,
        external_customer_id: attempt.external_customer_id
      )
      unless session.is_a?(HostedSession) && session.provider.to_s == attempt.provider &&
             session.mode.to_s == attempt.mode && session.account_key == attempt.account_key &&
             session.request_id == attempt.request_id && session.customer_reference == customer_reference &&
             session.price_reference == price.key && session.id.is_a?(String) && !session.id.strip.empty?
        raise CorrelationError, "Hosted checkout response does not match reserved attempt"
      end

      attempt.with_lock do
        if attempt.external_checkout_id && attempt.external_checkout_id != session.id
          raise CorrelationError, "Checkout response conflicts with correlated receipt"
        end
        attempt.update!(external_checkout_id: session.id)
      end
      session
    end
  end
end
