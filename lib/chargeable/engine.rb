require "rails"
require "action_controller/railtie"
require "rails/engine"

module Chargeable
  class Engine < ::Rails::Engine
    isolate_namespace Chargeable
  end
end
