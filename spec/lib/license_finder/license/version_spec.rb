# frozen_string_literal: true

require 'spec_helper'

module LicenseFinder
  describe License::Version do
    describe '.parse' do
      {
        'Apache-2.0' => [['apache', nil], '2.0'],
        'GPL-2.0-only' => [['gpl', nil], '2.0'],
        'CC-BY-NC-SA-4.0' => [['cc-by-nc-sa', nil], '4.0'],
        'OLDAP-2.0.1' => [['oldap', nil], '2.0.1'],
        'GFDL-1.3-only' => [['gfdl', nil], '1.3'],
        'GFDL-1.3-invariants-only' => [%w[gfdl -invariants], '1.3'],
        'GPL-2.0-invariants-only' => [%w[gpl -invariants-only], '2.0'],
        'Example-1.0-only' => [%w[example -only], '1.0'],
        'LPPL-1.3a' => [['lppl', nil], '1.3a'],
        'Artistic-1.0-Perl' => [%w[artistic -perl], '1.0'],
        'GFDL-1.3-no-invariants-only' => [%w[gfdl -no-invariants], '1.3']
      }.each do |identifier, (family, number)|
        it "finds the version in #{identifier}" do
          version = described_class.parse(identifier)
          expect(version.family).to eq family
          expect(version.number).to eq number
        end
      end

      ['', 'MIT', 'MIT-0', 'BSD-3-Clause', 'HP-1986', 'BSD-4.3TAHOE', '2.0', 'Apache 2.0', 'Example License-2.0', 'Apache-2.0+',
       'GPL-2.0-with-GCC-exception', 'GPL-2.0-with-Example-1.0',
       'LicenseRef-Foo-1.0', 'DocumentRef-Foo-1.0:LicenseRef-Foo-1.0'].each do |identifier|
        it "finds no version in #{identifier.inspect}" do
          expect(described_class.parse(identifier)).to be_nil
        end
      end
    end
  end
end
