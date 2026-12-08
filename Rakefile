require "rspec/core/rake_task"
require "rubygems/package"
require "fileutils"

RSpec::Core::RakeTask.new(:spec) do |task|
  task.pattern = ["spec/**/*_spec.rb", "gems/*/spec/**/*_spec.rb"]
end
task default: :spec

desc "Build all gems and check package boundaries"
task :package do
  root = __dir__
  output = File.join(root, "pkg")
  FileUtils.mkdir_p(output)

  [root, File.join(root, "gems/chargeable-creem"), File.join(root, "gems/chargeable-mono")].each do |directory|
    Dir.chdir(directory) do
      spec = Gem::Specification.load(Dir["*.gemspec"].fetch(0))
      destination = File.join(output, spec.file_name)
      Gem::Package.build(spec, false, false, destination)
      contents = Gem::Package.new(destination).contents
      abort "Unexpected files in #{spec.name}" if contents.any? { |path| path.match?(%r{\A(?:gems|playground|spec|\.github)/}) }
      entrypoint = "lib/#{spec.name}.rb"
      abort "Missing #{entrypoint}" unless contents.include?(entrypoint)
      puts "Verified package: #{spec.file_name}"
    end
  end
end
