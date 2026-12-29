# frozen_string_literal: true

require 'strscan'

module LicenseFinder
  class License
    # A recursive-descent parser for SPDX license expressions, in which AND binds more tightly than OR:
    #
    #   or_expression  = and_expression *( "OR" and_expression )
    #   and_expression = operand *( "AND" operand )
    #   operand        = "(" or_expression ")" / license
    #   license        = name / identifier "+"
    #
    # A name can be any text, not only an SPDX identifier, and can contain parentheses, as in "MIT License (MIT)".
    class ExpressionParser
      Malformed = Class.new(StandardError)

      AND = /(?<![^\s()])AND(?![^\s()])/
      OR = /(?<![^\s()])OR(?![^\s()])/
      NAME = /(?:\([^()]*\)|(?!#{AND}|#{OR})[^()])+/
      OR_LATER = /\A(?!LicenseRef-)([a-z0-9.-]+)\+\z/i

      # The start of a group, but not of a name that starts with parentheses, as in "(Modified) BSD".
      GROUP = /\((?!(?:(?!#{AND}|#{OR})[^()])*\)\s*(?!#{AND}|#{OR})[^\s)])/

      # Returns nil if the expression is malformed.
      def self.parse(expression)
        new(expression).parse
      end

      def initialize(expression)
        @expression = expression
        @scanner = StringScanner.new(expression)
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

        name = @expression.byteslice(start...@scanner.pos).strip
        License.find_known_by_name(name) || license_class.new(name, sub_licenses)
      end

      def operand
        @scanner.skip(/\s+/)
        if @scanner.skip(GROUP)
          or_expression.tap { @scanner.skip(/\)\s*/) || raise(Malformed) }
        else
          name = @scanner.scan(NAME) || raise(Malformed)
          license_named(name.strip)
        end
      end

      def license_named(name)
        License.find_known_by_name(name) || or_later(name) || Definitions.build_unrecognized(name)
      end

      def or_later(name)
        identifier = name[OR_LATER, 1]
        OrLaterLicense.new(name, [license_named(identifier)]) if identifier
      end
    end
  end
end
