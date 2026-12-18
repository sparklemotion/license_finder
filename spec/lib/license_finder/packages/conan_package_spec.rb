# frozen_string_literal: true

require 'spec_helper'

module LicenseFinder
  describe ConanPackage do
    subject { described_class.new('a package', '1.1.1', spec_licenses: ['MIT']) }

    its(:package_manager) { should == 'Conan' }
    its(:package_url) { should == 'https://conan.io/center/a+package/1.1.1' }
    its('licenses.first.name') { should == 'MIT' }
  end
end
