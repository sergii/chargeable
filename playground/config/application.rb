require_relative "boot"
require "rails"
require "action_controller/railtie"
Bundler.require(*Rails.groups)

module Playground
  class Application < Rails::Application
    config.eager_load = false
    config.secret_key_base = ENV.fetch("SECRET_KEY_BASE") { "playground-local-development-only" * 4 } unless Rails.env.production?
  end
end
