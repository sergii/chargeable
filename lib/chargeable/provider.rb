module Chargeable
  class Provider
    def capabilities
      [].freeze
    end

    def supports?(capability)
      capabilities.include?(capability)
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

    def create_checkout(customer_reference:, price_reference:)
      raise UnsupportedCapabilityError, "Checkout is not supported"
    end
  end
end
