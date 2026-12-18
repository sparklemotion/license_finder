# frozen_string_literal: true

require 'json'

module LicenseFinder
  class Conan < PackageManager
    def possible_package_paths
      [project_path.join('conanfile.txt'), project_path.join('conanfile.py')]
    end

    def package_management_command
      'conan'
    end

    def prepare_command
      'conan install .'
    end

    def current_packages
      dependency_nodes.group_by { |node| node.values_at('name', 'version') }.map do |(name, version), nodes|
        node = nodes.first
        ConanPackage.new(
          name,
          version,
          spec_licenses: Array(node['license']),
          homepage: node['homepage'],
          groups: nodes.all? { |n| n['context'] == 'build' } ? ['build'] : []
        )
      end
    end

    private

    def dependency_nodes
      graph = graph_info.fetch('graph')
      graph.fetch('nodes').reject { |id, node| graph.fetch('root').key?(id) || node['recipe'] == 'Platform' }.values
    end

    def graph_info
      command = 'conan graph info . --format=json'
      stdout, stderr, status = Dir.chdir(project_path) { Cmd.run(command) }
      raise "Command '#{command}' failed to execute: #{stderr}" unless status.success?

      JSON.parse(stdout)
    rescue JSON::ParserError => e
      raise "Command '#{command}' did not print JSON: #{e.message}\n#{stdout}"
    end
  end
end
