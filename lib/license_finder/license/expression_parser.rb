# frozen_string_literal: true

require 'strscan'

module LicenseFinder
  class License
    # A recursive-descent parser for SPDX license expressions, in which AND binds more tightly than OR:
    #
    #   or_expression  = and_expression *( "OR" and_expression )
    #   and_expression = operand *( "AND" operand )
    #   operand        = "(" or_expression ")" / license [ "WITH" name ]
    #   license        = name / identifier "+" / gnu_identifier "-or-later"
    #
    # A name can be any text, not only an SPDX identifier, and can contain parentheses, as in "MIT License (MIT)".
    class ExpressionParser
      Malformed = Class.new(StandardError)
      MAX_DEPTH = 100

      AND = /(?<![^\s()])AND(?![^\s()])/
      OR = /(?<![^\s()])OR(?![^\s()])/
      WITH = /(?<![^\s()])WITH(?![^\s()])/
      OPERATOR = /#{AND}|#{OR}|#{WITH}/
      NAME = /(?:\([^()]*\)|(?!#{OPERATOR})[^()])+/
      EXCEPTION = /\s*+(?!\()#{NAME}/
      OR_LATER = /\A(?!LicenseRef-)([a-z0-9.-]+)(?<!-only)\+\z/i

      # "Only" is stronger than "+", as in spdx-satisfies.
      GNU_ONLY_PLUS = /\A#{Version::GNU}-only\+\z/i

      GNU_OR_LATER = /\A(#{Version::GNU})-or-later\+?\z/i

      # The start of a group, but not of a name that starts with parentheses, as in "(Modified) BSD".
      GROUP = /\((?!(?:(?!#{OPERATOR})[^()])*\)\s*(?!#{OPERATOR})[^\s)])/

      # Returns nil if the expression is malformed.
      def self.parse(expression)
        new(expression).parse
      end

      def initialize(expression)
        @expression = expression
        @scanner = StringScanner.new(expression)
        @depth = 0
      end

      def parse
        license = or_expression
        return unless @scanner.eos?

        license.is_a?(AndLicense) ? license.class.new(@expression, license.sub_licenses) : license
      rescue Malformed
        nil
      end

      private

      def or_expression
        compound(OrLicense, OR) { and_expression }
      end

      def and_expression
        compound(AndLicense, AND) { operand }
      end

      def compound(license_class, operator)
        start = @scanner.pos
        sub_licenses = [yield]
        sub_licenses << yield while @scanner.skip(operator)
        return sub_licenses.first if sub_licenses.one?

        sub_licenses = sub_licenses.flat_map { |license| license.instance_of?(license_class) ? license.sub_licenses : [license] }
        name = @expression.byteslice(start...@scanner.pos).strip
        License.find_known_by_name(name) || license_class.new(name, sub_licenses)
      end

      def operand
        @scanner.skip(/\s+/)
        if @scanner.skip(GROUP)
          group
        else
          name = scan(NAME)
          @scanner.skip(WITH) ? with_exception(name, scan(EXCEPTION)) : license_named(name)
        end
      end

      def group
        @depth += 1
        raise Malformed if @depth > MAX_DEPTH

        license = or_expression
        @scanner.skip(/\)\s*/) || raise(Malformed)
        @depth -= 1
        license
      end

      def with_exception(name, exception)
        LicenseWithException.new("#{name} WITH #{exception}", license_named(name), exception)
      end

      def license_named(name)
        name = name.delete_suffix('+') if name.match?(GNU_ONLY_PLUS)
        identifier = name[GNU_OR_LATER, 1] || name[OR_LATER, 1]
        identifier ? OrLaterLicense.new(name, known_or_unrecognized(identifier)) : known_or_unrecognized(name)
      end

      def known_or_unrecognized(name)
        License.find_known_by_name(name) || Definitions.build_unrecognized(name)
      end

      def scan(pattern)
        @scanner.scan(pattern)&.strip || raise(Malformed)
      end
    end
  end
end
