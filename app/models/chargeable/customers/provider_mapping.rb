module Chargeable
  module Customers
    class ProviderMapping < Chargeable::ApplicationRecord
      self.table_name = "chargeable_customer_provider_mappings"

      belongs_to :identity, class_name: "Chargeable::Customers::Identity", inverse_of: :provider_mappings, optional: false

      validates :provider, presence: true, format: { with: /\A[a-z][a-z0-9_]*\z/ }
      validates :mode, inclusion: { in: %w[test production] }
      validates :account_key, :external_id, presence: true
      validates :identity_id, uniqueness: { scope: %i[provider mode account_key] }
      validates :external_id, uniqueness: { scope: %i[provider mode account_key] }
    end
  end
end
