# frozen_string_literal: true

require 'license_finder/license/text'
require 'license_finder/license/template'

require 'license_finder/license/matcher'
require 'license_finder/license/header_matcher'
require 'license_finder/license/any_matcher'
require 'license_finder/license/none_matcher'

require 'license_finder/license/definitions'
require 'license_finder/license/version'
require 'license_finder/license/expression_parser'

module LicenseFinder
  class License
    class << self
      def all
        @all ||= Definitions.all
      end

      def find_by_name(name)
        name ||= 'unknown'
        find_known_by_name(name) || ExpressionParser.parse(name) || Definitions.build_unrecognized(name)
      end

      def find_known_by_name(name)
        all.detect { |l| l.matches_name? l.stripped_name(name) }
      end

      def find_by_text(text)
        all.detect { |l| l.matches_text? text }
      end
    end

    def initialize(settings)
      @short_name  = settings.fetch(:short_name)
      @pretty_name = settings.fetch(:pretty_name, short_name)
      @spdx_id     = settings.fetch(:spdx_id, '')
      @other_names = settings.fetch(:other_names, [])
      @url         = settings.fetch(:url)
      @matcher     = settings.fetch(:matcher) { Matcher.from_template(Template.named(short_name)) }
    end

    attr_reader :url

    def name
      pretty_name
    end

    def standard_id
      spdx_id
    end

    def stripped_name(name)
      name.sub(/^The /i, '')
    end

    def matches_name?(name)
      names.map(&:downcase).include? name.to_s.downcase
    end

    def matches_text?(text)
      matcher.matches_text?(text)
    end

    def eql?(other)
      identity.eql?(other.identity)
    end

    def hash
      @hash ||= identity.hash
    end

    # Whether a package with this license is permitted when `other` is a permitted license.
    def permitted_by?(other)
      eql?(other) || includes?(other) || other.includes?(self)
    end

    # Whether this license offers `other`, or the first version of `other` if it is an OrLaterLicense.
    def includes?(_other)
      false
    end

    # Returns nil if the license identifier does not contain a version.
    def version
      Version.parse(standard_id.empty? ? name : standard_id)
    end

    def unrecognized_matcher?
      matcher.is_a?(NoneMatcher)
    end

    # The value that #eql? and #hash compare.
    def identity
      version || name.downcase
    end

    private

    attr_reader :short_name, :pretty_name, :other_names, :spdx_id, :matcher

    def names
      ([short_name, pretty_name, spdx_id] + other_names).uniq
    end
  end

  class AndLicense < License
    def initialize(name, sub_licenses)
      super(short_name: name, url: nil, matcher: NoneMatcher.new)
      @sub_licenses = sub_licenses
    end

    attr_reader :sub_licenses

    def identity
      [self.class, sub_licenses.to_set]
    end
  end

  class OrLicense < AndLicense
  end

  # A license identifier with a "+" or "-or-later" suffix, such as Apache-2.0+ or GPL-2.0-or-later.
  # It offers a choice between the license and any later version.
  class OrLaterLicense < License
    def initialize(name, license)
      super(short_name: name, url: nil, matcher: NoneMatcher.new)
      @license = license
    end

    attr_reader :license

    def includes?(other)
      other = other.license if other.is_a?(OrLaterLicense)
      return true if license.eql?(other)
      return false unless license.version && other.version

      other.version.at_least?(license.version)
    end

    def identity
      [self.class, license]
    end
  end

  class LicenseWithException < License
    def initialize(name, license, exception)
      super(short_name: name, url: nil, matcher: NoneMatcher.new)
      @license = license
      @exception = exception
    end

    attr_reader :license, :exception

    def permitted_by?(other)
      other.is_a?(LicenseWithException) && exception.downcase == other.exception.downcase && license.permitted_by?(other.license)
    end

    def identity
      [self.class, license, exception.downcase]
    end
  end
end
