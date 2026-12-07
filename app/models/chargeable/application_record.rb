module Chargeable
  class ApplicationRecord < ActiveRecord::Base
    self.abstract_class = true
  end
end
