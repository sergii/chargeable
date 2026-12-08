require "fileutils"

abort "Enable CREEM_SANDBOX=1 in development or test first" unless SandboxBilling.enabled?
FileUtils.mkdir_p(Rails.root.join("storage"))
ActiveRecord::Migration.verbose = false
ActiveRecord::MigrationContext.new(Rails.root.join("../db/migrate").to_s).migrate
SandboxBilling.prepare!
puts "Sandbox catalog ready (test mode only)"
