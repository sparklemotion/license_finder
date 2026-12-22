# frozen_string_literal: true

require 'spec_helper'
require 'fakefs/spec_helpers'

module LicenseFinder
  SETTINGS_DOT_GRADLE = <<-GRADLE
    rootProject.buildFileName = 'build-alt.gradle'
  GRADLE
  describe Gradle do
    let(:options) { {} }

    subject { Gradle.new(options.merge(project_path: Pathname('/fake/path'))) }

    let(:content) { [] }

    it_behaves_like 'a PackageManager'

    describe '#package_management_command' do
      it 'is gradle on Windows, so that where and cmd.exe find gradle.bat or gradle.exe' do
        allow(Platform).to receive(:windows?).and_return(true)
        expect(subject.package_management_command).to eq('gradle')
      end
    end

    describe '#current_packages' do
      let(:init_script) { Gradle::INIT_SCRIPT.to_s }

      def report_command(gradle, output_dir)
        %(#{gradle} --no-configuration-cache --init-script "#{init_script}" -PlicenseFinderOutputDir="#{output_dir}" licenseFinderReport)
      end

      def stub_gradle(reports = {}, stdout = '')
        allow(Dir).to receive(:chdir).with(Pathname('/fake/path')) { |&block| block.call }
        allow(SharedHelpers::Cmd).to receive(:run) do |command|
          output_dir = command[/-PlicenseFinderOutputDir="([^"]+)"/, 1]
          reports.each { |name, dependencies| File.write(File.join(output_dir, name), JSON.generate(dependencies)) }
          [stdout, '', cmd_success]
        end
      end

      it 'runs the licenseFinderReport task from the init script, with an output directory' do
        stub_gradle
        subject.current_packages
        expect(SharedHelpers::Cmd).to have_received(:run) do |command|
          output_dir = command[/-PlicenseFinderOutputDir="([^"]+)"/, 1]
          expect(command).to eq report_command(subject.package_management_command, output_dir)
        end
      end

      it 'ships an init script that defines the licenseFinderReport task' do
        expect(File.read(init_script)).to include("tasks.register('licenseFinderReport')")
      end

      it 'removes the output directory' do
        output_dir = nil
        allow(Dir).to receive(:chdir).with(Pathname('/fake/path')) { |&block| block.call }
        allow(SharedHelpers::Cmd).to receive(:run) do |command|
          output_dir = command[/-PlicenseFinderOutputDir="([^"]+)"/, 1]
          ['', '', cmd_success]
        end
        subject.current_packages
        expect(File.exist?(output_dir)).to be false
      end

      it 'uses the gradle wrapper, if present' do
        subject = Gradle.new(project_path: Pathname('features/fixtures/gradle-wrapper'))
        expect(Dir).to receive(:chdir).with(Pathname('features/fixtures/gradle-wrapper')).and_call_original
        wrapper = Platform.windows? ? 'gradlew.bat' : './gradlew'
        expect(SharedHelpers::Cmd).to receive(:run).with(a_string_starting_with("#{wrapper} ")).and_return(['', '', cmd_success])
        subject.current_packages
      end

      it 'uses custom subject command, if provided' do
        subject = Gradle.new(gradle_command: 'subjectfoo', project_path: Pathname('/fake/path'))
        stub_gradle
        subject.current_packages
        expect(SharedHelpers::Cmd).to have_received(:run).with(a_string_starting_with('subjectfoo --no-configuration-cache '))
      end

      it 'logs the warnings of the init script' do
        logger = double(:logger, debug: nil, info: nil)
        subject = Gradle.new(project_path: Pathname('/fake/path'), logger: logger)
        stub_gradle({}, <<~STDOUT)
          > Task :app:licenseFinderReport
          license_finder: project ':app' has no configuration 'release', so it reports 'runtimeClasspath'
        STDOUT
        subject.current_packages
        expect(logger).to have_received(:info).once
        expect(logger).to have_received(:info).with(Gradle, "project ':app' has no configuration 'release', so it reports 'runtimeClasspath'", color: :red)
      end

      it 'raises an error when gradle fails' do
        allow(Dir).to receive(:chdir).with(Pathname('/fake/path')) { |&block| block.call }
        allow(SharedHelpers::Cmd).to receive(:run).and_return(['', 'boom', cmd_failure])
        expect { subject.current_packages }.to raise_error(/licenseFinderReport' failed to execute: boom/)
      end

      context 'when dependencies are found' do
        before do
          stub_gradle(
            '%3A.json' => [
              { name: 'org.springframework:spring-aop:4.0.1.RELEASE', license: [] },
              { name: 'org.springframework:spring-core:4.0.1.RELEASE', license: [] }
            ]
          )
        end

        it 'lists all dependencies' do
          expect(subject.current_packages.map(&:name)).to eq %w[spring-aop spring-core]
        end

        it 'reports their versions' do
          expect(subject.current_packages.map(&:version)).to eq %w[4.0.1.RELEASE 4.0.1.RELEASE]
        end

        context 'when gradle group ids option is enabled' do
          let(:options) { { gradle_include_groups: true } }

          it 'lists the dependencies with the group id' do
            expect(subject.current_packages.map(&:name)).to eq %w[org.springframework:spring-aop org.springframework:spring-core]
          end
        end
      end

      context 'when a dependency is a file' do
        before { stub_gradle('%3A.json' => [{ name: 'data.json-0.2.3.jar', license: [] }]) }

        it 'lists it with an unknown version' do
          expect(subject.current_packages.map { |p| [p.name, p.version] }).to eq [['data.json-0.2.3.jar', 'unknown']]
        end
      end

      context 'when multiple licenses exist' do
        before do
          stub_gradle(
            '%3A.json' => [
              { name: 'a:b:1', license: [{ name: 'License 1', url: 'http://one' }, { name: 'License 2', url: 'http://two' }] }
            ]
          )
        end

        it 'lists all licenses' do
          expect(subject.current_packages.first.licenses.map(&:name)).to eq ['License 1', 'License 2']
        end
      end

      context 'when no licenses exist' do
        before { stub_gradle('%3A.json' => [{ name: 'a:b:1', license: [] }]) }

        it 'returns unknown' do
          expect(subject.current_packages.first.licenses.map(&:name)).to eq ['unknown']
        end
      end

      context 'when several projects report dependencies' do
        before do
          stub_gradle(
            '%3Amodule1.json' => [{ name: 'junit:junit:4.12', license: [] }],
            '%3Amodule2.json' => [
              { name: 'org.mockito:mockito-core:1.9.5', license: [] },
              { name: 'junit:junit:4.12', license: [] }
            ]
          )
        end

        it 'lists the dependencies of every project once' do
          expect(subject.current_packages.map(&:name)).to contain_exactly('junit', 'mockito-core')
        end
      end
    end

    describe '#active?' do
      include FakeFS::SpecHelpers

      context 'when dealing with root gradle project' do
        context "when there's a build.gradle" do
          it 'returns true' do
            FakeFS do
              FileUtils.mkdir_p '/fake/path'
              FileUtils.touch '/fake/path/build.gradle'

              expect(subject.active?).to be true
            end
          end
        end

        context "when there's no build.gradle or build.gradle.kts" do
          it 'returns false' do
            expect(subject.active?).to be false
          end
        end

        context "when there's build.gradle.kts" do
          it 'return true' do
            FakeFS do
              FileUtils.mkdir_p '/fake/path'
              FileUtils.touch '/fake/path/build.gradle.kts'

              expect(subject.active?).to be true
            end
          end
        end

        context "when there's a settings.gradle" do
          it 'uses the build.gradle referenced inside' do
            FakeFS do
              FileUtils.mkdir_p '/fake/path'
              File.open('/fake/path/settings.gradle', 'w') do |file|
                file.write SETTINGS_DOT_GRADLE
              end
              FileUtils.touch '/fake/path/build-alt.gradle'

              expect(subject.active?).to be true
            end
          end
        end
      end
    end

    describe '#project_root??' do
      include FakeFS::SpecHelpers

      context 'when dealing with root gradle project' do
        context "when there's a build.gradle" do
          it 'returns true' do
            FakeFS do
              FileUtils.mkdir_p '/fake/path'
              FileUtils.touch '/fake/path/build.gradle'

              expect(SharedHelpers::Cmd).to receive(:run).with("gradle -Dorg.gradle.jvmargs=-Xmx6144m properties | grep 'parent: '")
                                              .and_return(["parent: null\n", '', cmd_success])

              expect(subject.project_root?).to be true
            end
          end
        end

        context "when there's no build.gradle or build.gradle.kts" do
          it 'returns false' do
            FakeFS do
              FileUtils.mkdir_p '/fake/path'
              expect(SharedHelpers::Cmd).not_to receive(:run).with("gradle -Dorg.gradle.jvmargs=-Xmx6144m properties | grep 'parent: '")
              expect(subject.project_root?).to be false
            end
          end
        end

        context "when there's build.gradle.kts" do
          it 'return true' do
            FakeFS do
              FileUtils.mkdir_p '/fake/path'
              FileUtils.touch '/fake/path/build.gradle.kts'

              expect(SharedHelpers::Cmd).to receive(:run).with("gradle -Dorg.gradle.jvmargs=-Xmx6144m properties | grep 'parent: '")
                                              .and_return(["parent: null\n", '', cmd_success])

              expect(subject.project_root?).to be true
            end
          end
        end

        context "when there's a settings.gradle" do
          it 'uses the build.gradle referenced inside' do
            FakeFS do
              FileUtils.mkdir_p '/fake/path'
              File.open('/fake/path/settings.gradle', 'w') do |file|
                file.write SETTINGS_DOT_GRADLE
              end
              FileUtils.touch '/fake/path/build-alt.gradle'

              expect(SharedHelpers::Cmd).to receive(:run).with("gradle -Dorg.gradle.jvmargs=-Xmx6144m properties | grep 'parent: '")
                                              .and_return(["parent: null\n", '', cmd_success])

              expect(subject.project_root?).to be true
            end
          end
        end
      end

      context 'when dealing with a gradle subproject' do
        it 'returns false' do
          FakeFS do
            FileUtils.mkdir_p '/fake/path'
            FileUtils.touch '/fake/path/build.gradle'

            expect(SharedHelpers::Cmd).to receive(:run).with("gradle -Dorg.gradle.jvmargs=-Xmx6144m properties | grep 'parent: '")
                                            .and_return(["parent: root project 'parent-gradle-project'\n", nil, cmd_success])
            expect(subject.project_root?).to eq(false)
          end
        end
      end

      context 'when fetching module properties fail' do
        it 'raises an error' do
          FakeFS do
            FileUtils.mkdir_p '/fake/path'
            FileUtils.touch '/fake/path/build.gradle'

            expect(SharedHelpers::Cmd).to receive(:run).with("gradle -Dorg.gradle.jvmargs=-Xmx6144m properties | grep 'parent: '").and_return([nil, 'error', cmd_failure])

            expect { subject.project_root? }.to raise_error(%r{Command 'gradle -Dorg.gradle.jvmargs=-Xmx6144m properties \| grep 'parent: '' failed to execute in /fake/path: error})
          end
        end
      end
    end
  end
end
