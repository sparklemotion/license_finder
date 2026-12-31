# frozen_string_literal: true

module LicenseFinder
  class MavenDependencyFinder
    # A snapshot version resolved from a remote repository, e.g. 1.0-20240101.120000-1
    SNAPSHOT_TIMESTAMP = /(\A|-)\d{8}\.\d{6}-\d+\z/

    def initialize(project_path, m2_path)
      @project_path = project_path
      @m2_path = m2_path
    end

    def dependencies
      options = {
        'GroupTags' => { 'licenses' => 'license', 'dependencies' => 'dependency' },
        'ForceArray' => %w[license dependency]
      }

      Pathname
        .glob(@project_path.join('**', 'target', 'generated-resources', 'licenses.xml'))
        .map(&:read)
        .flat_map { |xml| XmlSimple.xml_in(xml, options)['dependencies'] }
        .reject(&:empty?)
        .each { |dep| add_info_from_m2(dep) }
    end

    # Add the name of the JAR file to allow later retrieval of license and notice files,
    # and add the name, description and URL from the POM XML file.
    def add_info_from_m2(dep)
      # Maven keeps a timestamped snapshot in the directory of its base version (1.0-SNAPSHOT),
      # under the timestamped file name and, usually, under the -SNAPSHOT file name as well.
      base_version = dep['version'].sub(SNAPSHOT_TIMESTAMP, '\1SNAPSHOT')
      m2_artifact_dir = @m2_path
        .join(dep['groupId'].tr('.', '/'))
        .join(dep['artifactId'])
        .join(base_version)
      artifact_basename = "#{dep['artifactId']}-#{dep['version']}"
      artifact_basename = "#{dep['artifactId']}-#{base_version}" unless File.exist?(m2_artifact_dir.join("#{artifact_basename}.pom"))

      # Basic support for Maven classifiers. So far, only "jakarta" is supported. Unfortunately,
      # we do not have access to the "classifier" field here (licenses.xml does not have it).
      jar_file = m2_artifact_dir.join("#{artifact_basename}.jar")
      jar_file = m2_artifact_dir.join("#{artifact_basename}-jakarta.jar") unless File.exist?(jar_file) || !File.exist?(m2_artifact_dir.join("#{artifact_basename}-jakarta.jar"))

      dep.store('jarFile', jar_file)

      add_info_from_pom(m2_artifact_dir.join("#{artifact_basename}.pom"), dep)
    end

    # Extract name, description and URL from pom.xml
    def add_info_from_pom(pom_file, dep)
      pom = XmlSimple.xml_in(pom_file.read, { 'ForceArray' => false })

      name = pom['name']
      dep.store('summary', name) unless name.nil?

      description = pom['description']
      dep.store('description', description) unless description.nil?

      url = pom['url']
      dep.store('homepage', url) unless url.nil?
    end
  end
end
