module Chargeable
  module Catalog
    class Price < Chargeable::ApplicationRecord
      self.table_name = "chargeable_prices"

      belongs_to :product, class_name: "Chargeable::Catalog::Product", inverse_of: :prices, optional: false
      has_many :provider_mappings, class_name: "Chargeable::Catalog::ProviderMapping", inverse_of: :price, dependent: :restrict_with_exception

      validates :key, presence: true, uniqueness: true, format: { with: /\A[a-z][a-z0-9_-]*\z/ }
      validates :currency, format: { with: /\A[A-Z]{3}\z/ }
      validates :amount_minor, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      validates :billing_interval, inclusion: { in: %w[day week month year] }, allow_nil: true
      validates :interval_count, numericality: { only_integer: true, greater_than: 0 }, if: :recurring?
      validates :interval_count, absence: true, unless: :recurring?

      def recurring?
        billing_interval.present?
      end

      def provider_mapping(provider:, mode:, account_key:)
        provider_mappings.find_by!(provider: provider, mode: mode, account_key: account_key)
      end
    end
  end
end
