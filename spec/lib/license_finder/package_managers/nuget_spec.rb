# frozen_string_literal: true

require 'spec_helper'
require 'fakefs/spec_helpers'
require 'tmpdir'
require 'zip'

module LicenseFinder
  describe Nuget do
    it_behaves_like 'a PackageManager'

    describe '#assemblies' do
      include FakeFS::SpecHelpers

      before do
        FileUtils.mkdir_p 'app/packages'
        FileUtils.mkdir_p 'app/Assembly1/'
        FileUtils.mkdir_p 'app/Assembly1.Tests/'
        FileUtils.mkdir_p 'app/Assembly2/'
        FileUtils.touch 'app/Assembly1/packages.config'
        FileUtils.touch 'app/Assembly1.Tests/packages.config'
        FileUtils.touch 'app/Assembly2/packages.config'
      end

      it 'finds dependencies all subdirectories containing a packages.config' do
        nuget = Nuget.new project_path: Pathname.new('app')
        expect(nuget.assemblies.map(&:name)).to match_array ['Assembly1', 'Assembly1.Tests', 'Assembly2']
      end

      context 'when packages.config is in .nuget directory' do
        before do
          FileUtils.mkdir_p 'app/.nuget'
          FileUtils.touch 'app/.nuget/packages.config'
        end

        it 'finds dependencies all subdirectories containing a packages.config' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect(nuget.assemblies.map(&:name)).to include('.nuget')
        end
      end
    end

    describe '#detected_package_path' do
      include FakeFS::SpecHelpers

      context 'when .nupkg files exist, but are not in .nuget directory' do
        before do
          FileUtils.mkdir_p 'app/submodule/vendor'
          FileUtils.touch 'app/submodule/vendor/package.nupkg'
          FileUtils.mkdir_p 'app/vendor'
          FileUtils.touch 'app/vendor/package.nupkg'
        end

        it 'returns vendored directory' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect(nuget.detected_package_path).to eq Pathname('/app/vendor')
        end
      end

      context 'when .nuget exists' do
        before do
          FileUtils.mkdir_p 'app/.nuget'
        end

        it 'returns the packages.config file path' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect(nuget.detected_package_path).to eq Pathname('app/.nuget')
        end
      end

      context 'when vendor/*.nupkg and .nuget/ are not present but packages.config file exists' do
        before do
          FileUtils.mkdir_p 'app'
          FileUtils.touch 'app/packages.config'
        end

        it 'returns the packages.config file' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect(nuget.detected_package_path).to eq Pathname('app/packages.config')
        end
      end

      context 'when *.sln file exists' do
        before do
          FileUtils.mkdir_p 'app'
          FileUtils.touch 'app/MyApp.sln'
        end

        it 'returns the solution file' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect(nuget.detected_package_path).to eq Pathname('/app/MyApp.sln')
        end
      end
    end

    describe '#current_packages' do
      include FakeFS::SpecHelpers
      before do
        FileUtils.mkdir_p 'app/packages'
        FileUtils.mkdir_p 'app/Assembly1/'
        FileUtils.mkdir_p 'app/Assembly1.Tests/'
        FileUtils.mkdir_p 'app/Assembly2/'
        FileUtils.mkdir_p '.nuget/packages/gotodependency/4.84.4790.14417'
        FileUtils.mkdir_p '.nuget/packages/obscuredependency/1.3.15'

        FileUtils.touch 'app/Assembly1/packages.config'
        FileUtils.touch 'app/Assembly1.Tests/packages.config'
        FileUtils.touch 'app/Assembly2/packages.config'
      end

      let(:assembly_1_packages) do
        <<-ONE
        <?xml version="1.0" encoding="utf-8"?>
        <packages>
          <package id="GoToDependency" version="4.84.4790.14417" targetFramework="net45" />
          <package id="ObscureDependency" version="1.3.15" targetFramework="net45" />
          <package id="OtherObscureDependency" version="2.4.2" targetFramework="net45" />
        </packages>
        ONE
      end

      let(:assembly_1_tests_packages) do
        <<-ONE
        <?xml version="1.0" encoding="utf-8"?>
        <packages>
          <package id="GoToDependency" version="4.84.4790.14417" targetFramework="net45" />
          <package id="TestFramework" version="5.0.1" targetFramework="net45" />
        </packages>
        ONE
      end

      let(:assembly_2_packages) do
        <<-ONE
        <?xml version="1.0" encoding="utf-8"?>
        <packages>
          <package id="ObscureDependency" version="1.3.15" targetFramework="net45" />
          <package id="CoolNewDependency" version="2.4.2" targetFramework="net45" />
        </packages>
        ONE
      end

      before do
        File.write('app/Assembly1/packages.config', assembly_1_packages)
        File.write('app/Assembly1.Tests/packages.config', assembly_1_tests_packages)
        File.write('app/Assembly2/packages.config', assembly_2_packages)

        allow(Dir).to receive(:home).and_return('.')
      end

      it 'lists all the packages used in an assembly with install paths' do
        nuget = Nuget.new project_path: Pathname.new('app')
        deps = %w[GoToDependency
                  ObscureDependency
                  OtherObscureDependency
                  TestFramework
                  CoolNewDependency]
        install_paths = [
          '/.nuget/packages/gotodependency/4.84.4790.14417',
          '/.nuget/packages/obscuredependency/1.3.15',
          nil
        ]

        expect(nuget.current_packages.map(&:name).uniq).to match_array(deps)
        expect(nuget.current_packages.map { |p| p.install_path && File.expand_path(p.install_path) }.uniq).to match_array(install_paths)
      end

      # cannot run on JRuby due to https://github.com/fakefs/fakefs/issues/303
      context 'when there is a .nupkg file', skip: LicenseFinder.broken_fakefs? do
        before do
          obscure_dependency_nuspec = <<-XML
            <?xml version="1.0"?>
            <package xmlns="http://schemas.microsoft.com/packaging/2010/07/nuspec.xsd">
              <metadata>
                <id>ObscureDependency</id>
                <version>1.3.15</version>
                <licenseUrl>http://www.opensource.org/licenses/mit-license.php</licenseUrl>
              </metadata>
            </package>
          XML
          File.write('app/packages/ObscureDependency.nuspec', obscure_dependency_nuspec)
          Dir.chdir 'app/packages' do
            Zip::File.open('ObscureDependency.1.3.15.nupkg', create: true) do |zipfile|
              zipfile.add('ObscureDependency.nuspec', 'ObscureDependency.nuspec')
            end
          end
        end

        it 'include the licenseUrl from the nuspec file' do
          nuget = Nuget.new project_path: Pathname.new('app')
          obscure_dep = nuget.current_packages.find { |dep| dep.name == 'ObscureDependency' }
          expect(obscure_dep.license_names_from_spec).to eq(['http://www.opensource.org/licenses/mit-license.php'])
        end
      end
    end

    describe '#current_packages with a <license> in the nuspec' do
      around do |example|
        Dir.mktmpdir do |dir|
          Dir.chdir(dir) { example.run }
        end
      end

      before do
        FileUtils.mkdir_p 'app/packages'
        File.write('app/packages.config', '<packages><package id="Thing" version="1.0.0" /></packages>')
        allow(Dir).to receive(:home).and_return(Dir.pwd)
      end

      let(:deprecated_url) { '<licenseUrl>https://aka.ms/deprecateLicenseUrl</licenseUrl>' }
      let(:mit_text) { License::Template.named('MIT').content }

      def license_names(metadata, files = {})
        nuspec = <<-XML
          <?xml version="1.0" encoding="utf-8"?>
          <package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
            <metadata>#{metadata}</metadata>
          </package>
        XML
        Zip::File.open('app/packages/Thing.1.0.0.nupkg', create: true) do |zipfile|
          files.merge('Thing.nuspec' => nuspec).each do |name, content|
            zipfile.get_output_stream(name) { |stream| stream.write(content) }
          end
        end

        Nuget.new(project_path: Pathname.new('app')).current_packages.first.licenses.map(&:name)
      end

      it 'uses a license expression instead of the licenseUrl' do
        metadata = '<license type="expression">MIT</license><licenseUrl>https://licenses.nuget.org/MIT</licenseUrl>'

        expect(license_names(metadata)).to eq(['MIT'])
      end

      it 'keeps a compound license expression whole' do
        metadata = "<license type=\"expression\">BSD-2-Clause OR MIT</license>#{deprecated_url}"

        expect(license_names(metadata)).to eq(['BSD-2-Clause OR MIT'])
      end

      it 'recognizes the text of a license file' do
        metadata = "<license type=\"file\">TERMS.md</license>#{deprecated_url}"

        expect(license_names(metadata, 'TERMS.md' => mit_text)).to eq(['MIT'])
      end

      it 'finds a license file written with backslashes and another case' do
        metadata = '<license type="file">.\\Docs\\terms.TXT</license>'

        expect(license_names(metadata, 'docs/Terms.txt' => mit_text)).to eq(['MIT'])
      end

      it 'reports unknown when the license file is missing' do
        metadata = "<license type=\"file\">TERMS.md</license>#{deprecated_url}"

        expect(license_names(metadata)).to eq(['unknown'])
      end

      it 'reports unknown when the license file is not a known license' do
        metadata = '<license type="file">TERMS.md</license>'

        expect(license_names(metadata, 'TERMS.md' => 'All rights reserved \u00A9')).to eq(['unknown'])
      end

      it 'ignores the deprecation placeholder URL' do
        expect(license_names(deprecated_url)).to eq(['unknown'])
      end

      it 'uses the licenseUrl when there is no license' do
        expect(license_names('<licenseUrl>https://example.com</licenseUrl>')).to eq(['https://example.com'])
      end
    end

    shared_examples 'a NuGet package manager' do
      describe '.prepare_command' do
        subject { Nuget.new project_path: Pathname.new('app') }
        it 'returns the correct prepare method' do
          expect(subject.prepare_command).to eq("#{nuget_cmd} restore")
        end
      end

      describe '.package_management_command' do
        it 'returns the correct package management command' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect(nuget.package_management_command).to eq(nuget_cmd)
        end
      end

      describe '.installed?' do
        it 'returns true if nuget installed' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect_any_instance_of(Logger).to receive(:debug)
          expect(SharedHelpers::Cmd).to receive(:run).with(nuget_check).and_return([nuget_location, '', cmd_success])
          expect(nuget.installed?).to eq(true)
        end

        it 'returns false if no nuget' do
          nuget = Nuget.new project_path: Pathname.new('app')
          expect_any_instance_of(Logger).to receive(:info)
          expect(SharedHelpers::Cmd).to receive(:run).with(nuget_check).and_return(['', '', cmd_failure])
          expect(nuget.installed?).to eq(false)
        end
      end

      describe '.prepare' do
        nuget_restore_output = <<-CMDOUTPUT
Restoring NuGet package ObscureDependency.1.3.15.
Restoring NuGet package CoolNewDependency.2.4.2.
        CMDOUTPUT

        nuget_restore_error = <<-CMDOUTPUT
Cannot determine the packages folder to restore NuGet packages. Please specify either -PackagesDirectory or -SolutionDirectory.
        CMDOUTPUT

        include FakeFS::SpecHelpers
        let(:log_directory) { '/path/to/project/logs/project' }
        let(:quiet_logger) { double(:logger) }
        let(:nuget) { Nuget.new project_path: Pathname.new('app'), log_directory: log_directory, logger: quiet_logger }

        before do
          allow(quiet_logger).to receive(:info)
        end

        context 'for projects with multiple solution files' do
          before do
            FileUtils.mkdir_p 'app'
            FileUtils.touch 'app/MyApp1.sln'
            FileUtils.touch 'app/MyApp2.sln'
          end

          it 'should call nuget restore on all solution files' do
            nuget2 = Nuget.new project_path: Pathname.new('app'), log_directory: log_directory, logger: quiet_logger
            expect(SharedHelpers::Cmd).to receive(:run).with("#{nuget_cmd} restore MyApp1.sln && #{nuget_cmd} restore MyApp2.sln")
                                              .and_return([nuget_restore_output, '', cmd_success])
            expect(SharedHelpers::Cmd).to_not receive(:run).with("#{nuget_cmd} restore MyApp1.sln && #{nuget_cmd} restore MyApp2.sln -PackagesDirectory #{Dir.home}/.nuget/packages")
            expect { nuget2.prepare }.to_not raise_error
          end
        end

        context 'for a nuget project' do
          before do
            FileUtils.mkdir_p 'app'
            FileUtils.touch 'app/MyApp.sln'
          end

          it 'should call nuget restore' do
            expect(SharedHelpers::Cmd).to receive(:run).with("#{nuget_cmd} restore")
                                                       .and_return([nuget_restore_output, '', cmd_success])
            expect(SharedHelpers::Cmd).to_not receive(:run).with("#{nuget_cmd} restore -PackagesDirectory #{Dir.home}/.nuget/packages")
            expect { nuget.prepare }.to_not raise_error
          end

          context 'if nuget complains about missing package directory' do
            it 'should call the fallback restore command with package directory set' do
              expect(SharedHelpers::Cmd).to receive(:run).with("#{nuget_cmd} restore")
                                                .and_return(['', nuget_restore_error, cmd_failure])
              expect(SharedHelpers::Cmd).to receive(:run).with("#{nuget_cmd} restore -PackagesDirectory #{Dir.home}/.nuget/packages")
                                                .and_return([nuget_restore_output, '', cmd_success])

              expect { nuget.prepare }.to_not raise_error
            end
          end

          context 'if nuget packages file is malformed' do
            it 'should raise an error' do
              expect(SharedHelpers::Cmd).to receive(:run).with("#{nuget_cmd} restore")
                                                .and_return(['some bad output', 'nuget called failed - bad sln file', cmd_failure])
              expect(SharedHelpers::Cmd).to_not receive(:run).with("#{nuget_cmd} restore -PackagesDirectory #{Dir.home}/.nuget/packages")

              expected_err_msg = "Prepare command '#{nuget_cmd} restore' failed\nnuget called failed - bad sln file\nsome bad output"
              expect { nuget.prepare }.to raise_error(/#{expected_err_msg}/)
            end
          end

          context 'if nuget complains about missing directory, but that also fails' do
            it 'should raise and error' do
              expect(SharedHelpers::Cmd).to receive(:run).with("#{nuget_cmd} restore")
                                                .and_return(['', nuget_restore_error, cmd_failure])
              expect(SharedHelpers::Cmd).to receive(:run).with("#{nuget_cmd} restore -PackagesDirectory #{Dir.home}/.nuget/packages")
                                                .and_return(['', 'nuget called failed - bad package error', cmd_failure])

              expected_err_msg = "Prepare command '#{nuget_cmd} restore -PackagesDirectory #{Dir.home}/.nuget/packages' failed\nnuget called failed - bad package error"
              expect { nuget.prepare }.to raise_error(/#{expected_err_msg}/)
            end
          end
        end
      end

      describe '.nuspec_license_names' do
        let(:thing1_spec) do
          <<-XML
          <?xml version="1.0" encoding="utf-8"?>
          <package xmlns="http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd">
            <metadata minClientVersion="3.6">
              <licenseUrl>https://example.com</licenseUrl>
            </metadata>
          </package>
          XML
        end

        it 'should find defined license URL' do
          expect(Nuget.nuspec_license_names(thing1_spec)).to eq(['https://example.com'])
        end
      end
    end

    context 'linux' do
      before(:each) do
        allow(LicenseFinder::Platform).to receive(:windows?).and_return(false)
      end

      let(:nuget_cmd) { 'mono /usr/local/bin/nuget.exe' }
      let(:nuget_check) { 'which mono && ls /usr/local/bin/nuget.exe' }
      let(:nuget_location) { "/usr/local/mono\n/usr/local/bin/nuget.exe" }

      it_behaves_like 'a NuGet package manager'
    end

    context 'windows' do
      before(:each) do
        allow(LicenseFinder::Platform).to receive(:windows?).and_return(true)
      end

      let(:nuget_cmd) { 'nuget' }
      let(:nuget_check) { 'where nuget' }
      let(:nuget_location) { 'C:\\ProgramData\\chocolatey\\bin\\NuGet.exe' }

      it_behaves_like 'a NuGet package manager'
    end
  end
end
