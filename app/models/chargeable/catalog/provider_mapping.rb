module Chargeable
  module Catalog
    class ProviderMapping < Chargeable::ApplicationRecord
      self.table_name = "chargeable_price_provider_mappings"

      belongs_to :price, class_name: "Chargeable::Catalog::Price", inverse_of: :provider_mappings, optional: false

      validates :provider, presence: true, format: { with: /\A[a-z][a-z0-9_]*\z/ }
      validates :mode, inclusion: { in: %w[test production] }
      validates :account_key, :external_id, presence: true
      validates :external_kind, inclusion: { in: %w[product price] }
      validates :price_id, uniqueness: { scope: %i[provider mode account_key] }
      validates :external_id, uniqueness: { scope: %i[provider mode account_key external_kind] }
    end
  end
end
