require_relative "lib/chargeable/mono/version"

Gem::Specification.new do |spec|
  spec.name = "chargeable-mono"
  spec.version = Chargeable::Mono::VERSION
  spec.authors = ["Chargeable contributors"]
  spec.summary = "Chargeable"
  spec.homepage = "https://github.com/sergii/chargeable"
  spec.license = "MIT"
  spec.required_ruby_version = "~> 4.0.0"
  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*", "CHANGELOG.md", "LICENSE"].select { |path| File.file?(path) }
  end
  spec.require_paths = ["lib"]
  spec.add_dependency "chargeable", "~> 0.0.1"
end
