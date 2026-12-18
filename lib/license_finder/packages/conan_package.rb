# frozen_string_literal: true

module LicenseFinder
  class ConanPackage < Package
    def package_manager
      'Conan'
    end

    def package_url
      "https://conan.io/center/#{CGI.escape(name)}/#{CGI.escape(version)}"
    end
  end
end
