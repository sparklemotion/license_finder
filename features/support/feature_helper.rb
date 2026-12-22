# frozen_string_literal: true

# These are integration tests, so reaching directly into LicenseFinder is forbidden
# DO NOT:
# require 'rubygems'
# require 'bundler/setup'
# require 'license_finder'

require_relative 'testing_dsl'

RSpec.configure do |rspec|
  rspec.default_formatter = 'doc'

  # A failure shows license_finder's whole output, which can be longer than RSpec's default limit.
  rspec.expect_with(:rspec) { |expectations| expectations.max_formatted_output_length = nil }

  rspec.before(:each) do
    LicenseFinder::TestingDSL::Paths.reset_projects!
  end
end
