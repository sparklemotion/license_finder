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

    describe '#at_least?' do
      def at_least?(identifier, other)
        described_class.parse(identifier).at_least?(described_class.parse(other))
      end

      it 'compares each number of the version' do
        versions = %w[X-1.0 X-1.0.1 X-1.02 X-1.3 X-1.3a X-1.3c X-1.10 X-2.0 X-10.0]
        versions.combination(2) do |earlier, later|
          expect(at_least?(later, earlier)).to be(true), "#{later} is at least #{earlier}"
          expect(at_least?(earlier, later)).to be(false), "#{earlier} is not at least #{later}"
        end
        versions.each { |version| expect(at_least?(version, version)).to be true }
      end

      it 'is false for another license' do
        expect(at_least?('LGPL-3.0-only', 'GPL-2.0-only')).to be false
        expect(at_least?('Artistic-2.0', 'Artistic-1.0-Perl')).to be false
      end
    end
  end
end
