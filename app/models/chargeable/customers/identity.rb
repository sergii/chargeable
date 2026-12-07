module Chargeable
  module Customers
    class Identity < Chargeable::ApplicationRecord
      self.table_name = "chargeable_customer_identities"

      has_many :provider_mappings, class_name: "Chargeable::Customers::ProviderMapping", inverse_of: :identity, dependent: :restrict_with_exception

      validates :reference, presence: true, uniqueness: true

      def provider_mapping(provider:, mode:, account_key:)
        provider_mappings.find_by(provider: provider, mode: mode, account_key: account_key)
      end
    end
  end
end
