# frozen_string_literal: true

module LicenseFinder
  class License
    # The version in an SPDX license identifier. "GPL-2.0" and "GPL-2.0-only" are both version 2.0 of "gpl".
    class Version
      # A number without a dot is not a version: BSD-3-Clause is not a later version of BSD-2-Clause.
      # The deprecated GPL-2.0-with-GCC-exception and GPL-3.0-with-GCC-exception have different exceptions.
      IDENTIFIER = /
        \A(?=[a-z0-9.-]+\z)(?!licenseref-|.*-with-)
        (?<name>.+?)-(?<number>\d+(?:\.\d+)+[a-z]?)(?<qualifier>-.+)?\z
      /x

      # The identifiers to which SPDX adds the -only and -or-later suffixes.
      GNU = /(?:[al]?gpl-\d+\.\d+|gfdl-\d+\.\d+(?:-(?:no-)?invariants)?)/i
      GNU_ONLY = /\A(#{GNU})-only\z/

      NO_COPYLEFT = %w[mpl -no-copyleft-exception].freeze

      # Returns nil if the identifier does not contain a version.
      def self.parse(identifier)
        match = IDENTIFIER.match(identifier.downcase.sub(GNU_ONLY, '\1'))
        new(match.values_at(:name, :qualifier), match[:number]) if match
      end

      attr_reader :family, :number

      # The family has a qualifier because GFDL-1.3-invariants-only is not a later version of GFDL-1.2-only.
      def initialize(family, number)
        @family = family
        @number = number
      end

      def at_least?(other)
        return true if eql?(other)

        base_family == other.family && (sort_key <=> other.sort_key).positive?
      end

      def eql?(other)
        other.is_a?(Version) && family == other.family && number == other.number
      end

      def hash
        [family, number].hash
      end

      protected

      # MPL-2.0-no-copyleft-exception is a later version of MPL-1.1, but not of MPL-2.0.
      def base_family
        family == NO_COPYLEFT ? [family.first, nil] : family
      end

      def sort_key
        [number.scan(/\d+/).map(&:to_i), number[/[a-z]\z/].to_s]
      end
    end
  end
end
