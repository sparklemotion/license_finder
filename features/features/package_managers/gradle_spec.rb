# frozen_string_literal: true

require_relative '../../support/feature_helper'

describe 'Gradle Dependencies' do
  # As a Java developer
  # I want to be able to manage Gradle dependencies

  let(:java_developer) { LicenseFinder::TestingDSL::User.new }

  specify 'are shown in reports for a single-module project' do
    LicenseFinder::TestingDSL::GradleProject.create
    java_developer.run_license_finder('single-module-gradle')
    expect(java_developer).to be_seeing_line 'junit, 4.11, "Common Public License Version 1.0"'
  end

  specify 'are shown in reports for a project with gradlew.bat', windows: true do
    LicenseFinder::TestingDSL::GradleProject::Wrapper.create
    java_developer.run_license_finder('gradle-wrapper')
    expect(java_developer).to be_seeing_line 'junit, 4.11, "Common Public License Version 1.0"'
    expect(LicenseFinder::TestingDSL::Paths.project('my_app/gradle-wrapper').join('gradlew.bat.ran')).to exist
  end

  specify 'are shown in reports for a project without a wrapper on Windows', windows: true do
    LicenseFinder::TestingDSL::GradleProject.create
    java_developer.run_license_finder('single-module-gradle')
    expect(java_developer).to be_seeing_line 'junit, 4.11, "Common Public License Version 1.0"'
  end

  specify 'show the license that a dependency inherits from its parent POM' do
    LicenseFinder::TestingDSL::GradleProject.create
    java_developer.run_license_finder('single-module-gradle')
    expect(java_developer).to be_seeing_line 'hamcrest-core, 1.3, "New BSD"'
  end

  specify 'show the license from a parent POM whose coordinates span lines' do
    LicenseFinder::TestingDSL::GradleProject::ParentPom.create
    java_developer.run_license_finder('parent-pom-gradle')
    expect(java_developer).to be_seeing_line 'child, 1.0, MIT'
  end

  specify 'show the dependencies of the configuration named by licenseFinderConfiguration' do
    LicenseFinder::TestingDSL::GradleProject::CustomConfiguration.create
    java_developer.run_license_finder('custom-configuration-gradle')
    expect(java_developer).to be_seeing_line 'test-only, 1.0, "Apache 2.0"'
  end

  specify 'show runtimeClasspath, with a warning, for a project without the configuration named by licenseFinderConfiguration' do
    LicenseFinder::TestingDSL::GradleProject::CustomConfiguration.create
    project_dir = LicenseFinder::TestingDSL::Paths.project('my_app/custom-configuration-gradle')
    java_developer.execute_command("license_finder --project_path #{project_dir}")
    expect(java_developer).to be_seeing_line 'runtime-only, 1.0, MIT'
    expect(java_developer).to be_seeing "project ':sub' has no configuration 'testRuntimeClasspath', so it reports 'runtimeClasspath'"
  end

  specify 'do not show a platform, which has no artifact' do
    LicenseFinder::TestingDSL::GradleProject.create
    java_developer.run_license_finder('single-module-gradle')
    expect(java_developer).to be_seeing_line 'junit, 4.11, "Common Public License Version 1.0"'
    expect(java_developer).to_not be_seeing_something_like(/junit-bom/)
  end

  specify 'are shown in reports for a multi-module project' do
    LicenseFinder::TestingDSL::GradleProject::MultiModule.create
    java_developer.run_license_finder('multi-module-gradle')
    expect(java_developer).to be_seeing_line 'junit, 4.12, "Eclipse Public License 1.0"'
    expect(java_developer).to be_seeing_line 'mockito-core, 1.9.5, MIT'
  end

  specify 'show both file-based jars and downloaded dependencies' do
    LicenseFinder::TestingDSL::GradleProject::FileBasedLibs.create
    java_developer.run_license_finder('file-based-libs-gradle')
    expect(java_developer).to be_seeing_line 'data.json-0.2.3.jar, unknown, unknown'
    expect(java_developer).to be_seeing_line 'guava, 18.0, "Apache 2.0"'
  end

  specify 'are shown in reports for a project with an alternate build.gradle file' do
    LicenseFinder::TestingDSL::AlternateBuildFileGradleProject.create
    java_developer.run_license_finder('alternate-build-file-gradle')
    expect(java_developer).to be_seeing_line 'junit, 4.11, "Common Public License Version 1.0"'
  end

  specify 'are shown in reports for a project with an kotlin build.gradle.kts file' do
    LicenseFinder::TestingDSL::KtsBuildFileGradleProject.create
    java_developer.run_license_finder('kts-build-file-gradle')
    expect(java_developer).to be_seeing_line 'kotlin-stdlib, 2.5.0, "Apache 2.0"'
  end
end
