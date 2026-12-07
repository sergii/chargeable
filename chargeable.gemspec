require_relative "lib/chargeable/version"

Gem::Specification.new do |spec|
  spec.name = "chargeable"
  spec.version = Chargeable::VERSION
  spec.authors = ["Chargeable contributors"]
  spec.summary = "Rails-first, provider-agnostic billing infrastructure"
  spec.homepage = "https://github.com/sergii/chargeable"
  spec.license = "MIT"
  spec.required_ruby_version = "~> 4.0.0"
  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*", "app/**/*", "config/**/*", "db/migrate/**/*", "README.md", "LICENSE"].select { |path| File.file?(path) }
  end
  spec.require_paths = ["lib"]
  spec.add_dependency "rails", "~> 8.1.0"
end
