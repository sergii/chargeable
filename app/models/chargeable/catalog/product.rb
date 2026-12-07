module Chargeable
  module Catalog
    class Product < Chargeable::ApplicationRecord
      self.table_name = "chargeable_products"

      has_many :prices, class_name: "Chargeable::Catalog::Price", inverse_of: :product, dependent: :restrict_with_exception

      validates :key, presence: true, uniqueness: true, format: { with: /\A[a-z][a-z0-9_-]*\z/ }
      validates :name, presence: true
    end
  end
end
