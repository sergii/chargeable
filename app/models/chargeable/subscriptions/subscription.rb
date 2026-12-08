module Chargeable
  module Subscriptions
    class Subscription < Chargeable::ApplicationRecord
      self.table_name = "chargeable_subscriptions"

      belongs_to :attempt, class_name: "Chargeable::Checkout::Attempt", optional: false
      belongs_to :last_receipt, class_name: "Chargeable::Webhooks::Receipt", optional: true

      validates :provider, :account_key, :external_id, :external_customer_id, :external_product_id, presence: true
      validates :mode, inclusion: { in: %w[test production] }
      validates :status, inclusion: { in: %w[awaiting_payment active canceled] }
    end
  end
end
