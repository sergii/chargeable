require "securerandom"

module Chargeable
  module Checkout
    def self.create(customer_reference:, price_key:, adapter:, request_id: SecureRandom.uuid)
      unless [customer_reference, price_key, request_id].all? { |value| value.is_a?(String) && !value.strip.empty? }
        raise ArgumentError, "Customer reference, price key and request ID are required"
      end
      unless adapter.is_a?(Chargeable::Provider) && (%i[hosted_checkout amount_hosted_checkout amount_recurring_checkout].any? { |capability| adapter.supports?(capability) })
        raise UnsupportedCapabilityError, "Hosted checkout is not supported"
      end

      if Attempt.connection_pool.with_connection { |connection| connection.transaction_open? }
        raise TransactionOpenError, "Checkout must start outside an open database transaction"
      end

      identity = Customers::Identity.find_by!(reference: customer_reference)
      price = Catalog::Price.find_by!(key: price_key)
      scope = { provider: adapter.provider_key, mode: adapter.mode, account_key: adapter.account_key }
      amount_capability = price.recurring? ? :amount_recurring_checkout : :amount_hosted_checkout
      amount_based = adapter.supports?(amount_capability)
      mapped = adapter.supports?(:hosted_checkout)
      if amount_based && mapped
        raise UnsupportedCapabilityError, "Ambiguous hosted checkout strategy"
      end
      unless amount_based || mapped
        raise UnsupportedCapabilityError, "Requested price type is not supported"
      end
      if amount_based && price.amount_minor <= 0
        raise ArgumentError, "Amount-based checkout requires a positive price"
      end
      mapping = price.provider_mapping(**scope) unless amount_based
      customer_mapping = identity.provider_mapping(**scope) unless amount_based

      begin
        attempt = Attempt.create!(
          **scope, identity: identity, price: price, request_id: request_id,
          external_kind: mapping&.external_kind, external_id: mapping&.external_id,
          external_customer_id: customer_mapping&.external_id,
          amount_minor: price.amount_minor, currency: price.currency,
          billing_interval: price.billing_interval, interval_count: price.interval_count
        )
      rescue ActiveRecord::RecordNotUnique
        raise DuplicateRequestError, "Checkout request already reserved", cause: nil
      end

      session = if amount_based && attempt.billing_interval
        adapter.create_recurring_checkout(
          customer_reference: customer_reference, price_reference: price.key,
          amount_minor: attempt.amount_minor, currency: attempt.currency, request_id: attempt.request_id,
          billing_interval: attempt.billing_interval, interval_count: attempt.interval_count
        )
      elsif amount_based
        adapter.create_amount_checkout(
          customer_reference: customer_reference, price_reference: price.key,
          amount_minor: attempt.amount_minor, currency: attempt.currency, request_id: attempt.request_id
        )
      else
        adapter.create_hosted_checkout(
          customer_reference: customer_reference, price_reference: price.key,
          external_kind: attempt.external_kind, external_id: attempt.external_id,
          request_id: attempt.request_id, external_customer_id: attempt.external_customer_id
        )
      end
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
