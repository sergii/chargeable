module Chargeable
  module Subscriptions
    class LifecycleError < Chargeable::Error; end

    Origin = Data.define(:subscription_id, :customer_id, :product_id)
    Change = Data.define(:subscription_id, :customer_id, :product_id, :kind, :period_start, :period_end, :transaction_id, :canceled_at)

    def self.register(attempt:, adapter:)
      scope = scope_for(adapter)
      attempt = Checkout::Attempt.find(attempt.id)
      verify_scope!(attempt, scope)
      unless attempt.completion_receipt_id && attempt.billing_interval.present? && attempt.interval_count.to_i.positive?
        raise LifecycleError, "A correlated recurring checkout is required"
      end

      receipt = attempt.completion_receipt
      verify_scope!(receipt, scope)
      origin = adapter.subscription_origin(receipt: receipt)
      unless origin.is_a?(Origin) && origin.product_id == attempt.external_id
        raise LifecycleError, "Subscription origin mismatch"
      end

      attempt.with_lock do
        # Revalidate the original completion under the current customer mapping.
        Checkout.correlate(receipt: receipt, adapter: adapter)
        subscription = Subscription.find_by(attempt_id: attempt.id)
        attributes = scope.merge(external_id: origin.subscription_id, external_customer_id: origin.customer_id, external_product_id: origin.product_id)
        if subscription
          unless attributes.all? { |key, value| subscription.public_send(key) == value }
            raise LifecycleError, "Subscription origin conflict"
          end
          subscription
        else
          Subscription.create!(**attributes, attempt: attempt)
        end
      end
    rescue ActiveRecord::RecordNotUnique
      raise LifecycleError, "Subscription identity conflict", cause: nil
    end

    def self.apply(receipt:, adapter:)
      scope = scope_for(adapter)
      unless receipt.is_a?(Webhooks::Receipt) && receipt.persisted?
        raise LifecycleError, "A persisted verified receipt is required"
      end

      receipt = Webhooks::Receipt.find(receipt.id)
      verify_scope!(receipt, scope)
      change = adapter.subscription_change(receipt: receipt)
      raise LifecycleError, "Invalid subscription change" unless change.is_a?(Change)

      subscription = Subscription.find_by!(**scope, external_id: change.subscription_id)
      subscription.with_lock do
        unless subscription.external_customer_id == change.customer_id && subscription.external_product_id == change.product_id
          raise LifecycleError, "Subscription customer or product mismatch"
        end

        if subscription.last_receipt_id == receipt.id
          next
        end
        if subscription.last_event_at && receipt.occurred_at <= subscription.last_event_at
          raise LifecycleError, "Stale or ambiguous event requires reconciliation"
        end
        if subscription.status == "canceled"
          raise LifecycleError, "Canceled subscription requires reconciliation"
        end

        case change.kind
        when :paid
          unless change.period_start.is_a?(Time) && change.period_end.is_a?(Time) &&
                 change.period_end > change.period_start && change.transaction_id.present?
            raise LifecycleError, "Invalid paid period"
          end
          if subscription.current_period_end && (change.period_end <= subscription.current_period_end || change.transaction_id == subscription.last_transaction_id)
            raise LifecycleError, "Non-advancing payment requires reconciliation"
          end
          subscription.assign_attributes(status: "active", current_period_start: change.period_start,
                                         current_period_end: change.period_end, last_transaction_id: change.transaction_id)
        when :canceled
          raise LifecycleError, "Invalid cancellation date" unless change.canceled_at.is_a?(Time)

          subscription.assign_attributes(status: "canceled", canceled_at: change.canceled_at)
        else
          raise LifecycleError, "Unsupported subscription change"
        end

        subscription.update!(last_receipt: receipt, last_event_at: receipt.occurred_at)
      end
      subscription
    end

    def self.scope_for(adapter)
      unless adapter.is_a?(Chargeable::Provider) && adapter.supports?(:subscription_lifecycle)
        raise UnsupportedCapabilityError, "Subscription lifecycle is not supported"
      end

      { provider: adapter.provider_key.to_s, mode: adapter.mode.to_s, account_key: adapter.account_key }
    end
    private_class_method :scope_for

    def self.verify_scope!(record, scope)
      unless scope.all? { |key, value| record.public_send(key) == value }
        raise LifecycleError, "Subscription scope mismatch"
      end
    end
    private_class_method :verify_scope!
  end
end
