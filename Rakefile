# frozen_string_literal: true

require 'bundler'
Bundler::GemHelper.install_tasks

require './lib/license_finder/platform'
require 'rspec/core/rake_task'
require 'pathname'
require 'yaml'

desc 'Run all specs in spec/'
RSpec::Core::RakeTask.new(:spec) do |t|
  t.fail_on_error = true
  t.pattern = './spec/**/*_spec.rb'
  t.rspec_opts = %w[--color]
end

# A feature tagged macos or windows runs only on that platform.
def other_platform_exclusions
  exclusions = []
  exclusions += %w[--tag ~macos] unless LicenseFinder::Platform.darwin?
  exclusions += %w[--tag ~windows] unless LicenseFinder::Platform.windows?
  exclusions
end

namespace :features do
  desc 'Run test tagged \'focus\''
  RSpec::Core::RakeTask.new(:focus) do |t|
    t.fail_on_error = true
    t.pattern = './features/**/*_spec.rb'
    t.rspec_opts = %w[--color --format d --tag focus] + other_platform_exclusions
  end
end

def feature_specs(shard)
  all = Dir['features/features/**/*_spec.rb']
  return all if shard.to_s.empty?

  shards = YAML.load_file('features/shards.yml')
  raise 'features/shards.yml: "other" is reserved for the feature specs that no shard lists' if shards.key?('other')

  shards.transform_values! do |patterns|
    patterns.flat_map do |pattern|
      paths = Dir["features/features/#{pattern}"].map { |path| Pathname(path).cleanpath.to_s } & all
      raise "features/shards.yml: #{pattern} matches no feature spec" if paths.empty?

      paths
    end
  end
  listed = shards.values.flatten
  duplicates = listed.select { |path| listed.count(path) > 1 }.uniq
  raise "features/shards.yml lists #{duplicates.join(', ')} more than once" if duplicates.any?

  specs = shard == 'other' ? all - listed : shards.fetch(shard) { raise "features/shards.yml has no shard named #{shard}" }
  raise "feature shard #{shard} has no feature specs" if specs.empty?

  specs
end

desc 'Run all specs in features/, or only the shard named by FEATURES_SHARD (see features/shards.yml)'
RSpec::Core::RakeTask.new(:features) do |t|
  t.fail_on_error = true
  t.pattern = feature_specs(ENV['FEATURES_SHARD'])
  t.rspec_opts = %w[--color --format d] + other_platform_exclusions
end

desc 'Check for non-Ruby development dependencies.'
task :check_dependencies do
  require './lib/license_finder'
  satisfied = true
  LicenseFinder::Scanner::PACKAGE_MANAGERS.each do |package_manager|
    satisfied = false unless package_manager.new(project_path: Pathname.new('')).installed?(LicenseFinder::Logger.new(LicenseFinder::Logger::MODE_INFO))
  end
  $stdout.flush
  exit 1 unless satisfied
end

task default: %i[spec features]
task spec: :check_dependencies
task features: :check_dependencies
task 'spec:focus': :check_dependencies
task 'features:focus': :check_dependencies
