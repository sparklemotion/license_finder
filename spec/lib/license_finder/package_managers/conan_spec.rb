# frozen_string_literal: true

require 'spec_helper'

module LicenseFinder
  describe Conan do
    subject { Conan.new(project_path: Pathname('/fake/path')) }

    it_behaves_like 'a PackageManager'

    describe '#current_packages' do
      let(:graph_info_command) { 'conan graph info . --format=json' }

      before do
        allow(Dir).to receive(:chdir).with(Pathname('/fake/path')) { |&block| block.call }
      end

      context 'when conan succeeds' do
        before do
          allow(SharedHelpers::Cmd).to receive(:run)
            .with(graph_info_command)
            .and_return([fixture_from('conan_graph_info.json'), '', cmd_success])
        end

        it 'lists each package once, without the consumer' do
          expect(subject.current_packages.map { |p| [p.name, p.version] }).to eq [
            ['range-v3', '0.10.0'],
            ['libcurl', '8.24.0'],
            ['m4', '1.4.19'],
            ['xz_utils', '5.8.5']
          ]
        end

        it 'reports the licenses the recipe declares' do
          licenses = subject.current_packages.to_h { |p| [p.name, p.licenses.map(&:name).sort] }

          expect(licenses['range-v3']).to eq ['BSL-1.0']
          expect(licenses['xz_utils']).to eq ['GPL-2.0-or-later', 'GPL-3.0-or-later', 'LGPL-2.1-or-later', 'The Unlicense']
        end

        it 'reports the homepage' do
          range_v3 = subject.current_packages.find { |p| p.name == 'range-v3' }

          expect(range_v3.homepage).to eq 'https://github.com/ericniebler/range-v3'
        end

        it 'puts the packages of the build context in the "build" group' do
          groups = subject.current_packages.to_h { |p| [p.name, p.groups] }

          expect(groups['range-v3']).to eq []
          expect(groups['m4']).to eq ['build']
        end
      end

      context 'when packages are in the host and build contexts' do
        before do
          allow(SharedHelpers::Cmd).to receive(:run)
            .with(graph_info_command)
            .and_return([fixture_from('conan_graph_info_contexts.json'), '', cmd_success])
        end

        it 'lists each version, without the consumer or the platform tools' do
          expect(subject.current_packages.map { |p| [p.name, p.version] }).to eq [
            ['protobuf', '5.27.0'],
            ['cmake', '4.5.1'],
            ['cmake', '3.30.1']
          ]
        end

        it 'leaves a package that the host context requires out of the "build" group' do
          groups = subject.current_packages.to_h { |p| ["#{p.name}/#{p.version}", p.groups] }

          expect(groups['protobuf/5.27.0']).to eq []
          expect(groups['cmake/3.30.1']).to eq ['build']
        end
      end

      it 'raises when conan prints something other than JSON' do
        allow(SharedHelpers::Cmd).to receive(:run)
          .with(graph_info_command)
          .and_return(["module level print\n{}", '', cmd_success])

        expect { subject.current_packages }.to raise_error(/#{Regexp.escape(graph_info_command)}.*module level print/m)
      end

      it 'raises when conan fails' do
        allow(SharedHelpers::Cmd).to receive(:run)
          .with(graph_info_command)
          .and_return(['', 'ERROR: something broke', cmd_failure])

        expect { subject.current_packages }.to raise_error(/ERROR: something broke/)
      end
    end

    it 'uses `conan install .` as the prepare command' do
      expect(subject.prepare_command).to eq 'conan install .'
    end

    it 'needs the conan command' do
      expect(subject.package_management_command).to eq 'conan'
    end
  end
end
