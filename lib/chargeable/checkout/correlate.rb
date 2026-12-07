module Chargeable
  module Checkout
    class DuplicateRequestError < Chargeable::Error; end
    class TransactionOpenError < Chargeable::Error; end
    class CorrelationError < Chargeable::Error; end

    Completion = Data.define(:request_id, :checkout_id, :external_kind, :external_id, :customer_id, :amount_minor, :currency)

    def self.correlate(receipt:, adapter:)
      unless adapter.is_a?(Chargeable::Provider) && adapter.supports?(:checkout_correlation)
        raise UnsupportedCapabilityError, "Checkout correlation is not supported"
      end
      raise CorrelationError, "A persisted verified receipt is required" unless receipt.is_a?(Webhooks::Receipt) && receipt.persisted?

      receipt = Webhooks::Receipt.find(receipt.id)
      scope = { provider: adapter.provider_key.to_s, mode: adapter.mode.to_s, account_key: adapter.account_key }
      unless scope.all? { |key, value| receipt.public_send(key) == value }
        raise CorrelationError, "Webhook scope mismatch"
      end

      completion = adapter.checkout_completion(receipt: receipt)
      raise CorrelationError, "Invalid checkout completion" unless completion.is_a?(Completion)

      attempt = Attempt.find_by!(**scope, request_id: completion.request_id)
      attempt.with_lock do
        if attempt.external_checkout_id && attempt.external_checkout_id != completion.checkout_id
          raise CorrelationError, "Checkout ID mismatch"
        end
        unless attempt.external_kind == completion.external_kind && attempt.external_id == completion.external_id &&
               attempt.amount_minor == completion.amount_minor && attempt.currency == completion.currency
          raise CorrelationError, "Checkout product or amount mismatch"
        end

        mapping = attempt.identity.provider_mapping(**scope)
        expected_customer = attempt.external_customer_id || mapping&.external_id
        if expected_customer && expected_customer != completion.customer_id
          raise CorrelationError, "Checkout customer mismatch"
        end
        existing = Customers::ProviderMapping.find_by(**scope, external_id: completion.customer_id)
        if existing && existing.identity_id != attempt.identity_id
          raise CorrelationError, "External customer belongs to another identity"
        end

        if attempt.completion_receipt_id && attempt.completion_receipt_id != receipt.id
          raise CorrelationError, "Checkout already correlated with another receipt"
        end

        attempt.update!(external_checkout_id: completion.checkout_id, completion_receipt: receipt)
      end
      attempt
    rescue ActiveRecord::RecordNotUnique
      raise CorrelationError, "Checkout identity conflict", cause: nil
    end
  end
end
