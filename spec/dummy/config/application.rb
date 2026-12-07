require "rails"
require "action_controller/railtie"
require "active_record/railtie"
require "chargeable"

module Dummy
  class Application < Rails::Application
    config.eager_load = false
    config.secret_key_base = "dummy-test-only-secret" * 4
    config.hosts.clear
  end
end
