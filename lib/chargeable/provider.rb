module Chargeable
  class Provider
    def capabilities
      [].freeze
    end

    def supports?(capability)
      capabilities.include?(capability)
    end

    def subscription_origin(receipt:)
      raise UnsupportedCapabilityError, "Subscription lifecycle is not supported"
    end

    def subscription_change(receipt:)
      raise UnsupportedCapabilityError, "Subscription lifecycle is not supported"
    end

    def checkout_completion(receipt:)
      raise UnsupportedCapabilityError, "Checkout correlation is not supported"
    end

    def verify_webhook(raw_body:, signature:)
      raise UnsupportedCapabilityError, "Webhook verification is not supported"
    end

    def create_hosted_checkout(customer_reference:, price_reference:, external_kind:, external_id:, request_id:, external_customer_id: nil)
      raise UnsupportedCapabilityError, "Hosted checkout is not supported"
    end

    def create_amount_checkout(customer_reference:, price_reference:, amount_minor:, currency:, request_id:)
      raise UnsupportedCapabilityError, "Amount-based checkout is not supported"
    end

    def create_recurring_checkout(customer_reference:, price_reference:, amount_minor:, currency:, billing_interval:, interval_count:, request_id:)
      raise UnsupportedCapabilityError, "Amount-based recurring checkout is not supported"
    end

    def subscription_schedule(external_checkout_id:)
      raise UnsupportedCapabilityError, "Subscription schedule read is not supported"
    end

    def subscription_charge_history(external_checkout_id:, date_from:, date_to: nil, page: 1, limit: 20)
      raise UnsupportedCapabilityError, "Subscription charge history is not supported"
    end

    def cancel_subscription_schedule(external_checkout_id:)
      raise UnsupportedCapabilityError, "Subscription cancellation is not supported"
    end

    def payment_snapshot(external_checkout_id:)
      raise UnsupportedCapabilityError, "Payment confirmation is not supported"
    end

    def payment_notice(receipt:)
      raise UnsupportedCapabilityError, "Payment confirmation is not supported"
    end

    def create_checkout(customer_reference:, price_reference:)
      raise UnsupportedCapabilityError, "Checkout is not supported"
    end
  end
end
