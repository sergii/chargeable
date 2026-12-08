module Chargeable
  module Checkout
    class Attempt < Chargeable::ApplicationRecord
      self.table_name = "chargeable_checkout_attempts"

      belongs_to :identity, class_name: "Chargeable::Customers::Identity", optional: false
      belongs_to :price, class_name: "Chargeable::Catalog::Price", optional: false
      belongs_to :completion_receipt, class_name: "Chargeable::Webhooks::Receipt", optional: true

      has_one :subscription_cancellation, class_name: "Chargeable::Subscriptions::Cancellation", dependent: :restrict_with_exception
      has_one :payment, class_name: "Chargeable::Payments::Payment", dependent: :restrict_with_exception

      validates :provider, :account_key, :request_id, :currency, presence: true
      validate :mapping_pair
      validates :mode, inclusion: { in: %w[test production] }
      validates :amount_minor, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

      def status
        return :correlated if completion_receipt_id
        return :pending if external_checkout_id

        :unresolved
      end

      private

      def mapping_pair
        return if external_kind.nil? && external_id.nil?
        return if external_kind.present? && external_id.present?

        errors.add(:external_id, "must be present together with external kind, or both must be nil")
      end
    end
  end
end
