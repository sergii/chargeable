require_relative "boot"
require "rails"
require "action_controller/railtie"
require "active_record/railtie"
Bundler.require(*Rails.groups)

module Playground
  class Application < Rails::Application
    config.root = File.expand_path("..", __dir__)
    config.eager_load = false
    config.action_controller.allow_forgery_protection = !Rails.env.test? || ENV["PLAYGROUND_BROWSER_ACCEPTANCE"] == "1"
    config.filter_parameters += %i[password api_key secret signature customer product object metadata email name token cardToken maskedPan paymentInfo walletData]
    config.hosts = ["localhost", "127.0.0.1"]
    if ENV["PLAYGROUND_WEBHOOK_HOST"].present?
      config.hosts << ENV.fetch("PLAYGROUND_WEBHOOK_HOST")
    end
    config.secret_key_base = ENV.fetch("SECRET_KEY_BASE") { "playground-local-development-only" * 4 } unless Rails.env.production?
  end
end
