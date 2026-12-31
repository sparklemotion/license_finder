# frozen_string_literal: true

require 'spec_helper'

module LicenseFinder
  RSpec::Matchers.define :be_the_same_license_as do |other|
    match { |license| license.eql?(other) && other.eql?(license) && license.hash == other.hash }
    match_when_negated { |license| !license.eql?(other) && !other.eql?(license) }
  end

  shared_examples 'a license without a definition' do
    it 'has no URL' do
      expect(subject.url).to be_nil
    end

    it 'is unrecognized' do
      expect(subject).to be_unrecognized_matcher
      expect(subject).not_to be_matches_text('MIT OR ISC')
    end

    it 'has an empty SPDX identifier' do
      expect(subject.standard_id).to eq ''
    end
  end

  describe AndLicense do
    let(:mit) { License.find_by_name('MIT') }
    let(:isc) { License.find_by_name('ISC') }
    subject { described_class.new('MIT AND ISC', [mit, isc]) }

    it_behaves_like 'a license without a definition'

    it 'has a name and sub-licenses' do
      expect(subject.name).to eq 'MIT AND ISC'
      expect(subject.sub_licenses).to eq [mit, isc]
    end

    it 'is the same license in any order' do
      expect(subject).to be_the_same_license_as described_class.new('ISC AND MIT', [isc, mit])
    end

    it 'is not the same license as one with other sub-licenses' do
      expect(subject).not_to be_the_same_license_as described_class.new('MIT AND ISC', [mit])
      expect(subject).not_to be_the_same_license_as mit
    end

    it 'is not the same license as a choice between its sub-licenses' do
      expect(subject).not_to be_the_same_license_as OrLicense.new('MIT AND ISC', [mit, isc])
    end

    describe '.find_by_name' do
      it 'should create a compound AND license' do
        license = License.find_by_name('(MIT AND CC0-1.0)')
        expect(license.name).to eq '(MIT AND CC0-1.0)'
        expect(license).to be_an_instance_of(AndLicense)
        expect(license.sub_licenses.map(&:name)).to eq ['MIT', 'CC0 1.0 Universal']
      end
    end
  end

  describe OrLicense do
    let(:mit) { License.find_by_name('MIT') }
    let(:isc) { License.find_by_name('ISC') }
    subject { described_class.new('MIT OR ISC', [mit, isc]) }

    it_behaves_like 'a license without a definition'

    it 'has a name and sub-licenses' do
      expect(subject.name).to eq 'MIT OR ISC'
      expect(subject.sub_licenses).to eq [mit, isc]
    end

    it 'is the same license in any order' do
      expect(subject).to be_the_same_license_as described_class.new('ISC OR MIT', [isc, mit])
    end

    it 'is the same license when a nested license is in another order' do
      ruby = License.find_by_name('Ruby')
      one = AndLicense.new('(MIT OR ISC) AND Ruby', [subject, ruby])
      other = AndLicense.new('Ruby AND (ISC OR MIT)', [ruby, described_class.new('ISC OR MIT', [isc, mit])])
      expect(one).to be_the_same_license_as other
    end

    describe '.find_by_name' do
      it 'should create a compound OR license' do
        license = License.find_by_name('MIT OR CC0-1.0')
        expect(license.name).to eq 'MIT OR CC0-1.0'
        expect(license).to be_an_instance_of(OrLicense)
        expect(license.sub_licenses.map(&:name)).to eq ['MIT', 'CC0 1.0 Universal']
      end
    end
  end

  describe 'comparing licenses of different classes' do
    mit = License.find_by_name('MIT')
    isc = License.find_by_name('ISC')
    [
      mit,
      AndLicense.new('MIT AND ISC', [mit, isc]),
      OrLicense.new('MIT OR ISC', [mit, isc]),
      OrLaterLicense.new('MIT+', mit),
      LicenseWithException.new('MIT WITH Example-exception', mit, 'Example-exception')
    ].permutation(2) do |license, other|
      it "finds that #{license.name} is not #{other.name}" do
        expect(license.eql?(other)).to be false
      end
    end

    it 'hashes a deeply nested license in a short time' do
      license = (1..100).inject(mit) { |nested, _| AndLicense.new('nested', [OrLicense.new('nested', [nested, isc]), isc]) }
      expect(Timeout.timeout(5) { license.hash }).to be_an(Integer)
    end
  end

  describe OrLaterLicense do
    let(:apache) { License.find_by_name('Apache-2.0') }
    subject { described_class.new('Apache-2.0+', apache) }

    it_behaves_like 'a license without a definition'

    it 'has a name and a license' do
      expect(subject.name).to eq 'Apache-2.0+'
      expect(subject.license).to be apache
    end

    it 'is the same license as one with the same license' do
      expect(subject).to be_the_same_license_as described_class.new('Apache License 2.0+', apache)
    end

    it 'is not the same license as its license, or as one with another version' do
      expect(subject).not_to be_the_same_license_as apache
      expect(subject).not_to be_the_same_license_as described_class.new('Apache-2.0+', License.find_by_name('Apache-1.1'))
    end

    it 'is the same license with either suffix' do
      expect(License.find_by_name('GPL-2.0+')).to be_the_same_license_as License.find_by_name('GPL-2.0-or-later')
    end
  end

  describe LicenseWithException do
    let(:gpl) { License.find_by_name('GPL-2.0-only') }
    subject { described_class.new('GPL-2.0-only WITH Example-exception', gpl, 'Example-exception') }

    it_behaves_like 'a license without a definition'

    it 'has a name, a license and an exception' do
      expect(subject.name).to eq 'GPL-2.0-only WITH Example-exception'
      expect(subject.license).to be gpl
      expect(subject.exception).to eq 'Example-exception'
    end

    it 'is the same license for another name of the license and any case of the exception' do
      expect(subject).to be_the_same_license_as described_class.new('GPLv2 WITH example-EXCEPTION', gpl, 'example-EXCEPTION')
    end

    it 'is not the same license without the exception, or with another license or exception' do
      expect(subject).not_to be_the_same_license_as gpl
      expect(subject).not_to be_the_same_license_as described_class.new(subject.name, gpl, 'Other-exception')
      expect(subject).not_to be_the_same_license_as described_class.new(subject.name, License.find_by_name('MIT'), 'Example-exception')
    end
  end

  describe License do
    describe '.find_by_name' do
      it 'should find a registered license' do
        license = License.find_by_name('Expat')
        expect(license.name).to eq 'MIT'
      end

      it 'should ignore certain prefixes of name' do
        license = License.find_by_name('The MIT License')
        expect(license.name).to eq 'MIT'
      end

      it 'should make an unrecognized license' do
        license = License.find_by_name('not a known license')
        expect(license.name).to eq 'not a known license'
      end

      it 'should make an unrecognized license from a malformed expression' do
        license = License.find_by_name('(MIT OR ISC')
        expect(license).to be_an_instance_of(License)
        expect(license).to be_unrecognized_matcher
        expect(license.name).to eq '(MIT OR ISC'
      end

      context 'making the default license' do
        it "sets the name to 'unknown'" do
          expect(License.find_by_name(nil).name).to eq('unknown')
        end

        it 'does not equal other uses of the default license' do
          expect(License.find_by_name(nil)).not_to eq(License.find_by_name(nil))
        end
      end
    end

    describe '.find_by_text' do
      it 'should find a registered license' do
        license = License.find_by_text('This gem is released under the MIT license')
        expect(license.name).to eq 'MIT'
      end

      it 'returns nil if not found' do
        license = License.find_by_text('foo')

        expect(license).to be_nil
      end
    end

    def make_license(settings = {})
      defaults = {
        short_name: 'Default Short Name',
        url: 'http://example.com/license',
        matcher: License::Matcher.from_text('Default Matcher')
      }

      License.new(defaults.merge(settings))
    end

    describe '#matches_name?' do
      it 'should match on short_name' do
        expect(make_license(short_name: 'Foo')).to be_matches_name 'Foo'
      end

      it 'should match on pretty name' do
        expect(make_license(pretty_name: 'Foo')).to be_matches_name 'Foo'
      end

      it 'should match on alternative names' do
        license = make_license(other_names: %w[Foo Bar])
        expect(license).to be_matches_name 'Foo'
        expect(license).to be_matches_name 'Bar'
      end

      it 'should ignore case' do
        expect(make_license(pretty_name: 'Foo')).to be_matches_name 'foo'
        expect(make_license(pretty_name: 'foo')).to be_matches_name 'Foo'
      end

      it 'should not fail if pretty_name or other_names are omitted' do
        expect(make_license).to be_matches_name 'Default Short Name'
      end
    end

    describe '.matches_text?' do
      it 'should match on text' do
        license = make_license(matcher: License::Matcher.from_regex(/The license text/))
        expect(license).to be_matches_text 'The license text'
        expect(license).not_to be_matches_text 'Some other text'
      end

      it 'should match regardless of placeholder names, whitespace, or quotes' do
        license_text = <<-LICENSE
          The "company" of <company name> shall not be
          held `responsible` for 'anything'.
        LICENSE
        license = make_license(matcher: License::Matcher.from_text(License::Text.normalize_punctuation(license_text)))

        expect(license).to be_matches_text <<-FILE
          The ''company'' of foo bar *%*%*%*%
          shall not be held "responsible" for `anything`.
        FILE
      end

      it "should match even if whitespace at beginning and end don't match" do
        template = License::Template.new("\nThe license text")
        license = make_license(matcher: License::Matcher.from_template(template))
        expect(license).to be_matches_text "The license text\n"
      end
    end

    describe '#eql?' do
      it 'should ignore the -only suffix of a GNU license' do
        expect(License.find_by_name('GPL-2.0')).to be_the_same_license_as License.find_by_name('GPL-2.0-only')
        expect(License.find_by_name('LGPL-2.0')).to be_the_same_license_as License.find_by_name('lgpl-2.0-only')
      end

      it 'should not ignore the -only suffix of another license' do
        expect(License.find_by_name('Example-1.0')).not_to be_the_same_license_as License.find_by_name('Example-1.0-only')
        expect(License.find_by_name('LicenseRef-Foo-1.0')).not_to be_the_same_license_as License.find_by_name('LicenseRef-Foo-1.0-only')
      end

      it 'should not ignore the version' do
        expect(License.find_by_name('GPL-2.0-only')).not_to be_the_same_license_as License.find_by_name('GPL-3.0-only')
        expect(License.find_by_name('LPL-1.02')).not_to be_the_same_license_as License.find_by_name('LPL-1.2')
      end

      it 'should ignore case' do
        expect(make_license(short_name: 'Foo')).to be_the_same_license_as make_license(short_name: 'foo')
      end

      it 'should compare the pretty name' do
        license = make_license(pretty_name: 'Foo')
        expect(license).to be_the_same_license_as make_license(short_name: 'Other', pretty_name: 'Foo')
        expect(license).not_to be_the_same_license_as make_license(pretty_name: 'Bar')
      end
    end

    it 'should default pretty_name to short_name' do
      expect(make_license.name).to eq('Default Short Name')
    end
  end

  describe '.unrecognized_matcher?' do
    context 'when the license has unrecognized matcher' do
      let(:license) { License::Definitions.build_unrecognized('unknown') }

      it 'should return true' do
        expect(license.unrecognized_matcher?).to be_truthy
      end
    end

    context 'when the license does not have unrecognized matcher' do
      let(:license) { License.find_by_name('The MIT License') }

      it 'should return false' do
        expect(license.unrecognized_matcher?).to be_falsy
      end
    end
  end
end
