module Chargeable
  module Checkout
    Session = Data.define(:id, :customer_reference, :price_reference, :simulated)
  end
end
