# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

module LicenseFinder
  describe MavenDependencyFinder do
    around do |example|
      Dir.mktmpdir do |dir|
        @tmp = Pathname(dir)
        example.run
      end
    end

    let(:project_path) { @tmp.join('project') }
    let(:m2_path) { @tmp.join('m2') }
    let(:artifact_dir) { m2_path.join('com', 'example', 'tool') }

    subject { described_class.new(project_path, m2_path) }

    def write_licenses_xml(version)
      licenses_xml = project_path.join('target', 'generated-resources', 'licenses.xml')
      licenses_xml.dirname.mkpath
      licenses_xml.write(<<~XML)
        <?xml version="1.0" encoding="UTF-8" standalone="no"?>
        <licenseSummary>
          <dependencies>
            <dependency>
              <groupId>com.example</groupId>
              <artifactId>tool</artifactId>
              <version>#{version}</version>
              <licenses>
                <license>
                  <name>MIT</name>
                </license>
              </licenses>
            </dependency>
          </dependencies>
        </licenseSummary>
      XML
    end

    def write_artifact(version_dir, basename, name)
      dir = artifact_dir.join(version_dir)
      dir.mkpath
      dir.join("#{basename}.jar").write('')
      dir.join("#{basename}.pom").write(<<~XML)
        <project>
          <name>#{name}</name>
          <description>A tool</description>
          <url>https://example.com/tool</url>
        </project>
      XML
    end

    it 'reads the jar and pom of a release version' do
      write_licenses_xml('1.2')
      write_artifact('1.2', 'tool-1.2', 'Tool')

      dep = subject.dependencies.first

      expect(dep['jarFile']).to eq(artifact_dir.join('1.2', 'tool-1.2.jar'))
      expect(dep['summary']).to eq('Tool')
      expect(dep['description']).to eq('A tool')
      expect(dep['homepage']).to eq('https://example.com/tool')
    end

    context 'with a snapshot that was installed locally' do
      it 'reads the jar and pom of the snapshot' do
        write_licenses_xml('1.2-SNAPSHOT')
        write_artifact('1.2-SNAPSHOT', 'tool-1.2-SNAPSHOT', 'Tool snapshot')

        dep = subject.dependencies.first

        expect(dep['jarFile']).to eq(artifact_dir.join('1.2-SNAPSHOT', 'tool-1.2-SNAPSHOT.jar'))
        expect(dep['summary']).to eq('Tool snapshot')
      end
    end

    context 'with a timestamped snapshot from a remote repository' do
      before { write_licenses_xml('1.2-20240101.120000-3') }

      it 'looks for the timestamped files in the directory of the base version' do
        write_artifact('1.2-SNAPSHOT', 'tool-1.2-20240101.120000-3', 'Tool timestamped')
        write_artifact('1.2-SNAPSHOT', 'tool-1.2-SNAPSHOT', 'Tool snapshot')

        dep = subject.dependencies.first

        expect(dep['version']).to eq('1.2-20240101.120000-3')
        expect(dep['jarFile']).to eq(artifact_dir.join('1.2-SNAPSHOT', 'tool-1.2-20240101.120000-3.jar'))
        expect(dep['summary']).to eq('Tool timestamped')
      end

      it 'falls back to the -SNAPSHOT files when the timestamped files are missing' do
        write_artifact('1.2-SNAPSHOT', 'tool-1.2-SNAPSHOT', 'Tool snapshot')

        dep = subject.dependencies.first

        expect(dep['jarFile']).to eq(artifact_dir.join('1.2-SNAPSHOT', 'tool-1.2-SNAPSHOT.jar'))
        expect(dep['summary']).to eq('Tool snapshot')
      end
    end
  end
end
