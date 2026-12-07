module Chargeable
  class Provider
    def capabilities
      [].freeze
    end

    def supports?(capability)
      capabilities.include?(capability)
    end

    def create_checkout(customer_reference:, price_reference:)
      raise UnsupportedCapabilityError, "Checkout is not supported"
    end
  end
end
