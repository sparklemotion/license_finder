# frozen_string_literal: true

require 'spec_helper'

module LicenseFinder
  describe PipPackage do
    subject { described_class.new('a package', '1.1.1', {}) }

    its(:package_url) { should == 'https://pypi.org/project/a+package/1.1.1/' }

    describe '#licenses' do
      it 'recognizes the license from a PEP 639 license expression' do
        spec = { 'license' => nil, 'license_expression' => 'MIT', 'classifiers' => [] }
        package = described_class.new('jsonschema', '4.26.0', spec)

        expect(package.licenses.map(&:name)).to eq(['MIT'])
      end

      it 'recognizes each license of a compound license expression' do
        spec = { 'license' => nil, 'license_expression' => 'Apache-2.0 OR BSD-2-Clause' }
        package = described_class.new('packaging', '26.0', spec)

        expect(package.licenses.map(&:name)).to eq(['Apache-2.0 OR BSD-2-Clause'])
        expect(package.licenses.first.sub_licenses.map(&:name)).to eq(['Apache 2.0', 'Simplified BSD'])
      end
    end

    describe '.license_names_from_spec' do
      before do
        allow(License).to receive(:find_by_name).and_return(license)
      end

      context 'when license name is supported' do
        let(:spec) { { 'license' => 'some-license' } }
        let(:license) { instance_double(LicenseFinder::License, unrecognized_matcher?: false) }

        it 'should return license name from license parameter' do
          expect(described_class.license_names_from_spec(spec)).to eq(['some-license'])
        end
      end

      context 'when license name is not supported' do
        let(:spec) do
          {
            'license' => 'some-license',
            'classifiers' => [
              'some-info',
              'License :: OSI Approved :: Apache Software License'
            ]

          }
        end
        let(:license) { instance_double(LicenseFinder::License, unrecognized_matcher?: true) }

        it 'should return license name from classifier parameter' do
          expect(described_class.license_names_from_spec(spec)).to eq(['Apache Software License'])
        end
      end

      context 'when only a license expression is provided (PEP 639)' do
        let(:license) { instance_double(LicenseFinder::License, unrecognized_matcher?: false) }

        it 'returns the license expression when license is missing' do
          spec = { 'license' => nil, 'license_expression' => 'MIT', 'classifiers' => [] }
          expect(described_class.license_names_from_spec(spec)).to eq(['MIT'])
        end

        it 'returns the license expression when license is empty or UNKNOWN' do
          expect(described_class.license_names_from_spec({ 'license' => '', 'license_expression' => 'MIT' })).to eq(['MIT'])
          expect(described_class.license_names_from_spec({ 'license' => 'UNKNOWN', 'license_expression' => 'MIT' })).to eq(['MIT'])
        end

        it 'does not split a compound license expression' do
          spec = { 'license_expression' => 'Apache-2.0 OR BSD-2-Clause' }
          expect(described_class.license_names_from_spec(spec)).to eq(['Apache-2.0 OR BSD-2-Clause'])
        end

        it 'prefers the license parameter when both are provided' do
          spec = { 'license' => 'some-license', 'license_expression' => 'MIT' }
          expect(described_class.license_names_from_spec(spec)).to eq(['some-license'])
        end
      end

      context 'when multiple licenses are provided' do
        context 'when all licenses are supported' do
          let(:spec) { { 'license' => 'some-license or some-other-license' } }
          let(:license) { instance_double(LicenseFinder::License, unrecognized_matcher?: false) }

          it 'should return license name from license parameter' do
            expect(described_class.license_names_from_spec(spec)).to eq(%w[some-license some-other-license])
          end
        end

        context 'when any of the licenses are unsupported' do
          let(:spec) do
            {
              'license' => 'some-license or some-other-license',
              'classifiers' => [
                'some-info',
                'License :: OSI Approved :: Apache Software License',
                'License :: OSI Approved :: BSD License'
              ]

            }
          end
          let(:license) { instance_double(LicenseFinder::License, unrecognized_matcher?: true) }

          it 'should return license name from classifier parameter' do
            expect(described_class.license_names_from_spec(spec)).to eq(['Apache Software License', 'BSD License'])
          end
        end
      end
    end
  end
end
