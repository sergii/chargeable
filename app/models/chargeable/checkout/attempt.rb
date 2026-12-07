module Chargeable
  module Checkout
    class Attempt < Chargeable::ApplicationRecord
      self.table_name = "chargeable_checkout_attempts"

      belongs_to :identity, class_name: "Chargeable::Customers::Identity", optional: false
      belongs_to :price, class_name: "Chargeable::Catalog::Price", optional: false
      belongs_to :completion_receipt, class_name: "Chargeable::Webhooks::Receipt", optional: true

      validates :provider, :account_key, :request_id, :external_kind, :external_id, :currency, presence: true
      validates :mode, inclusion: { in: %w[test production] }
      validates :amount_minor, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

      def status
        return :correlated if completion_receipt_id
        return :pending if external_checkout_id

        :unresolved
      end
    end
  end
end
