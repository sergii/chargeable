ENV["RAILS_ENV"] = "test"
require "spec_helper"
require_relative "dummy/config/environment"
require "rspec/rails"

ActiveRecord::Migration.verbose = false
ActiveRecord::MigrationContext.new(File.expand_path("../db/migrate", __dir__)).migrate
