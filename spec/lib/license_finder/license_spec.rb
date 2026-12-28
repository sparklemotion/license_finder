# frozen_string_literal: true

require 'spec_helper'

module LicenseFinder
  describe AndLicense do
    describe '.find_by_name' do
      it 'should create a compound OR license' do
        license = License.find_by_name('(MIT AND CC0-1.0)')
        expect(license.name).to eq '(MIT AND CC0-1.0)'
        expect(license.is_a?(AndLicense)).to eq true
      end
      it 'should create populate sub licenses for compound AND' do
        license = License.find_by_name('(MIT AND CC0-1.0)')
        expect(license.sub_licenses[0].name).to eq 'MIT'
        expect(license.sub_licenses[1].name).to eq 'CC0 1.0 Universal'
      end
    end
  end
  describe OrLicense do
    describe '.find_by_name' do
      # sub licenses case already tested on and, since this is subclass
      it 'should create a compound OR license' do
        license = License.find_by_name('MIT OR CC0-1.0')
        expect(license.name).to eq 'MIT OR CC0-1.0'
        expect(license.is_a?(OrLicense)).to eq true
      end
    end
  end
  describe 'License expressions' do
    def structure(license)
      case license
      when OrLicense then [:or, *license.sub_licenses.map { |sub| structure(sub) }]
      when AndLicense then [:and, *license.sub_licenses.map { |sub| structure(sub) }]
      else license.name
      end
    end

    {
      'MIT OR ISC OR Ruby' => [:or, 'MIT', 'ISC', 'ruby'],
      'MIT AND ISC AND Ruby' => [:and, 'MIT', 'ISC', 'ruby'],
      'MIT AND ISC OR Ruby' => [:or, [:and, 'MIT', 'ISC'], 'ruby'],
      'Ruby OR MIT AND ISC' => [:or, 'ruby', [:and, 'MIT', 'ISC']],
      '(MIT OR ISC) AND Ruby' => [:and, [:or, 'MIT', 'ISC'], 'ruby'],
      'Ruby AND (MIT OR ISC)' => [:and, 'ruby', [:or, 'MIT', 'ISC']],
      '(MIT OR ISC) AND (Ruby OR WTFPL)' => [:and, [:or, 'MIT', 'ISC'], [:or, 'ruby', 'WTFPL']],
      'WTFPL OR (Ruby AND (MIT OR ISC))' => [:or, 'WTFPL', [:and, 'ruby', [:or, 'MIT', 'ISC']]],
      '((MIT OR ISC))' => [:or, 'MIT', 'ISC'],
      '(MIT) OR (ISC)' => [:or, 'MIT', 'ISC'],
      '(MIT)' => 'MIT',
      '(MIT)OR(ISC)' => [:or, 'MIT', 'ISC'],
      "( MIT  OR\tISC )\nAND Ruby" => [:and, [:or, 'MIT', 'ISC'], 'ruby'],
      '(GPL-2.0-only WITH Classpath-exception-2.0 OR MIT) AND ISC' => [:and, [:or, 'GPL-2.0-only WITH Classpath-exception-2.0', 'MIT'], 'ISC']
    }.each do |expression, expected|
      it "parses #{expression.inspect}" do
        expect(structure(License.find_by_name(expression))).to eq expected
      end
    end

    it 'keeps parentheses that are part of a license name' do
      license = License.find_by_name('(MIT License (MIT) OR Custom (see LICENSE)) AND ISC')
      expect(structure(license)).to eq [:and, [:or, 'MIT', 'Custom (see LICENSE)'], 'ISC']
    end

    it 'keeps parentheses that start a license name' do
      license = License.find_by_name('MIT OR (Modified) BSD AND ((c) Example Inc. OR ISC)')
      expect(structure(license)).to eq [:or, 'MIT', [:and, '(Modified) BSD', [:or, '(c) Example Inc.', 'ISC']]]
    end

    it 'finds a license whose name contains an operator' do
      license = License.find_by_name('COMMON DEVELOPMENT AND DISTRIBUTION LICENSE (CDDL) Version 1.0 OR MIT')
      expect(structure(license)).to eq [:or, 'Common Development and Distribution License 1.0', 'MIT']
    end

    it 'does not read an operator inside a word' do
      license = License.find_by_name('OR-Tools AND BRAND OR AND-1.0 AND VENDOR')
      expect(structure(license)).to eq [:or, [:and, 'OR-Tools', 'BRAND'], [:and, 'AND-1.0', 'VENDOR']]
    end

    it 'names each compound license with its part of the expression' do
      license = License.find_by_name('((MIT OR ISC) AND Ruby OR WTFPL)')
      expect(license.name).to eq '((MIT OR ISC) AND Ruby OR WTFPL)'
      expect(license.sub_licenses.first.name).to eq '(MIT OR ISC) AND Ruby'
      expect(license.sub_licenses.first.sub_licenses.first.name).to eq 'MIT OR ISC'
    end

    it 'names a compound license that follows multibyte characters' do
      license = License.find_by_name('Licença Pública OR MIT AND ISC')
      expect(license.sub_licenses.last.name).to eq 'MIT AND ISC'
    end

    [
      '',
      'MIT OR',
      'OR MIT',
      'MIT OR OR ISC',
      'MIT OR AND ISC',
      'MIT OR ()',
      '(MIT OR ISC',
      'MIT OR ISC)',
      'MIT OR (ISC',
      '(MIT OR ISC) Ruby',
      '(MIT OR ISC) WITH Classpath-exception-2.0'
    ].each do |malformed|
      it "makes an unrecognized license from #{malformed.inspect}" do
        license = License.find_by_name(malformed)
        expect(license).to be_an_instance_of(License)
        expect(license).to be_unrecognized_matcher
        expect(license.name).to eq malformed
      end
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
