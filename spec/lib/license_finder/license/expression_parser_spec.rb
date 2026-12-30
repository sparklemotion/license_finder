# frozen_string_literal: true

require 'spec_helper'

module LicenseFinder
  describe License::ExpressionParser do
    describe '.parse' do
      def structure(license)
        case license
        when OrLaterLicense then [:or_later, structure(license.license)]
        when LicenseWithException then [:with, structure(license.license), license.exception]
        when OrLicense then [:or, *license.sub_licenses.map { |sub| structure(sub) }]
        when AndLicense then [:and, *license.sub_licenses.map { |sub| structure(sub) }]
        else license.name
        end
      end

      def self.it_parses(expression, expected)
        it "parses #{expression.inspect}" do
          expect(structure(described_class.parse(expression))).to eq expected
        end
      end

      def self.it_rejects(expression)
        it "returns nil for #{expression.inspect}" do
          expect(described_class.parse(expression)).to be_nil
        end
      end

      context 'with AND and OR' do
        it_parses 'MIT', 'MIT'
        it_parses 'MIT OR ISC', [:or, 'MIT', 'ISC']
        it_parses 'MIT AND ISC', [:and, 'MIT', 'ISC']
        it_parses 'MIT OR ISC OR Ruby', [:or, 'MIT', 'ISC', 'ruby']
        it_parses 'MIT AND ISC AND Ruby', [:and, 'MIT', 'ISC', 'ruby']
        it_parses 'MIT AND ISC OR Ruby', [:or, [:and, 'MIT', 'ISC'], 'ruby']
        it_parses 'Ruby OR MIT AND ISC', [:or, 'ruby', [:and, 'MIT', 'ISC']]
        it_parses 'MIT or ISC', 'MIT or ISC'
        it_parses 'OR-Tools AND BRAND OR AND-1.0 AND VENDOR', [:or, [:and, 'OR-Tools', 'BRAND'], [:and, 'AND-1.0', 'VENDOR']]
        it_parses "MIT\tOR\nISC", [:or, 'MIT', 'ISC']

        it_rejects ''
        it_rejects ' '
        it_rejects 'OR'
        it_rejects 'MIT OR'
        it_rejects 'OR MIT'
        it_rejects 'MIT OR OR ISC'
        it_rejects 'MIT OR AND ISC'
      end

      context 'with parentheses' do
        it_parses '(MIT OR ISC) AND Ruby', [:and, [:or, 'MIT', 'ISC'], 'ruby']
        it_parses 'Ruby AND (MIT OR ISC)', [:and, 'ruby', [:or, 'MIT', 'ISC']]
        it_parses '(MIT OR ISC) AND (Ruby OR WTFPL)', [:and, [:or, 'MIT', 'ISC'], [:or, 'ruby', 'WTFPL']]
        it_parses 'WTFPL OR (Ruby AND (MIT OR ISC))', [:or, 'WTFPL', [:and, 'ruby', [:or, 'MIT', 'ISC']]]
        it_parses 'MIT AND (ISC AND Ruby)', [:and, 'MIT', 'ISC', 'ruby']
        it_parses '((MIT OR ISC) OR Ruby) OR WTFPL', [:or, 'MIT', 'ISC', 'ruby', 'WTFPL']
        it_parses '(MIT OR ISC AND (Ruby AND WTFPL)) OR EPL-2.0', [:or, 'MIT', [:and, 'ISC', 'ruby', 'WTFPL'], 'Eclipse 2.0']
        it_parses '((MIT OR ISC))', [:or, 'MIT', 'ISC']
        it_parses '(MIT)', 'MIT'
        it_parses '(MIT) OR (ISC)', [:or, 'MIT', 'ISC']
        it_parses '(MIT)OR(ISC)', [:or, 'MIT', 'ISC']
        it_parses ' ( MIT  OR ISC )  AND Ruby ', [:and, [:or, 'MIT', 'ISC'], 'ruby']

        it_rejects '()'
        it_rejects 'MIT OR ()'
        it_rejects '(MIT OR ISC'
        it_rejects 'MIT OR ISC)'
        it_rejects 'MIT OR (ISC'
        it_rejects '(MIT OR ISC) Ruby'
        it_rejects 'MIT (ISC OR Ruby'

        it 'parses 100 nested groups' do
          expect(structure(described_class.parse("#{'(' * 100}MIT#{')' * 100}"))).to eq 'MIT'
        end

        it 'parses more than 100 groups that are not nested' do
          expect(described_class.parse((['(MIT)'] * 101).join(' OR ')).sub_licenses.size).to eq 101
        end

        it 'returns nil for more than 100 nested groups' do
          expect(described_class.parse("#{'(' * 101}MIT#{')' * 101}")).to be_nil
          expect(described_class.parse("#{'(MIT AND (ISC OR ' * 10_000}Ruby#{'))' * 10_000}")).to be_nil
          expect(described_class.parse('(' * 10_000)).to be_nil
        end
      end

      context 'with the "+" or "-or-later" suffix' do
        it_parses 'Apache-2.0+', [:or_later, 'Apache 2.0']
        it_parses 'Example-1.0+', [:or_later, 'Example-1.0']
        it_parses 'MIT AND CDDL-1.0+', [:and, 'MIT', [:or_later, 'Common Development and Distribution License 1.0']]
        it_parses '(Apache-2.0+ OR MIT) AND ISC', [:and, [:or, [:or_later, 'Apache 2.0'], 'MIT'], 'ISC']
        it_parses 'Apache-2.0 +', 'Apache-2.0 +'
        it_parses 'Apache-2.0++', 'Apache-2.0++'
        it_parses 'LicenseRef-23+', 'LicenseRef-23+'
        it_parses 'GPL-2.0-or-later', [:or_later, 'GPL-2.0']
        it_parses 'gpl-2.0-OR-LATER', [:or_later, 'gpl-2.0']
        it_parses 'GPL-2.0-or-later+', [:or_later, 'GPL-2.0']
        it_parses 'GPL-2.0-or-later-or-later', 'GPL-2.0-or-later-or-later'
        it_parses 'GPL-custom-1.0-or-later', 'GPL-custom-1.0-or-later'
        it_parses 'GFDL-1.3-no-invariants-or-later', [:or_later, 'GFDL-1.3-no-invariants']
        it_parses 'GPLv2+', [:or_later, 'GPLv2']
        it_parses 'GPL-2.0-only+', 'GPLv2'
        it_parses 'gpl-2.0-ONLY+', 'GPLv2'
        it_parses 'Example-1.0-only+', 'Example-1.0-only+'
        it_parses 'LicenseRef-Foo-1.0-or-later', 'LicenseRef-Foo-1.0-or-later'
        it_parses 'Example 1.0-or-later', 'Example 1.0-or-later'
        it_parses 'Example-1.0-or-later', 'Example-1.0-or-later'
        it_parses 'GPL-2.0-only-or-later', 'GPL-2.0-only-or-later'
        it_parses 'AGPL-1.0-or-later', [:or_later, 'AGPL-1.0']
        it_parses 'GFDL-1.3-or-later', [:or_later, 'GFDL-1.3']
      end

      context 'with WITH' do
        it_parses 'GPL-2.0-only WITH Classpath-exception-2.0', [:with, 'GPLv2', 'Classpath-exception-2.0']
        it_parses 'EPL-2.0+ WITH Example-exception', [:with, [:or_later, 'Eclipse 2.0'], 'Example-exception']
        it_parses 'MIT AND ISC WITH Example-exception', [:and, 'MIT', [:with, 'ISC', 'Example-exception']]
        it_parses '(ISC WITH Example-exception OR MIT) AND Ruby', [:and, [:or, [:with, 'ISC', 'Example-exception'], 'MIT'], 'ruby']
        it_parses '(ISC WITH Example-exception)', [:with, 'ISC', 'Example-exception']
        it_parses 'ISC with Example-exception', 'ISC with Example-exception'
        it_parses 'WITH-1.0 AND HEREWITH', [:and, 'WITH-1.0', 'HEREWITH']
        it_parses 'Foo WITHOUT Warranty', 'Foo WITHOUT Warranty'
        it_parses 'Foo NOTWITH Warranty', 'Foo NOTWITH Warranty'

        it_rejects 'ISC WITH'
        it_rejects 'WITH Example-exception'
        it_rejects 'MIT OR ISC WITH'
        it_rejects 'MIT OR WITH Example-exception'
        it_rejects 'MIT OR ISC WITH (Example-exception)'
        it_rejects '(MIT) WITH Example-exception'
        it_rejects '(ISC WITH Example-exception) License'
        it_rejects '(MIT OR ISC) WITH Example-exception'
        it_rejects 'MIT OR ISC WITH Example-exception WITH Other-exception'
      end

      context 'with the examples in the SPDX specification' do
        it_parses 'CDDL-1.0+', [:or_later, 'Common Development and Distribution License 1.0']
        it_parses 'LicenseRef-MIT-Style-1', 'LicenseRef-MIT-Style-1'
        it_parses 'DocumentRef-spdx-tool-1.2:LicenseRef-MIT-Style-2', 'DocumentRef-spdx-tool-1.2:LicenseRef-MIT-Style-2'
        it_parses 'LGPL-2.1-only OR MIT OR BSD-3-Clause', [:or, 'GNU Lesser General Public License version 2.1', 'MIT', 'New BSD']
        it_parses 'LGPL-2.1-only AND MIT AND BSD-2-Clause', [:and, 'GNU Lesser General Public License version 2.1', 'MIT', 'Simplified BSD']
        it_parses 'GPL-2.0-or-later WITH Bison-exception-2.2', [:with, [:or_later, 'GPL-2.0'], 'Bison-exception-2.2']
        it_parses 'LGPL-2.1-only OR BSD-3-Clause AND MIT', [:or, 'GNU Lesser General Public License version 2.1', [:and, 'New BSD', 'MIT']]
        it_parses 'MIT AND (LGPL-2.1-or-later OR BSD-3-Clause)', [:and, 'MIT', [:or, [:or_later, 'LGPL-2.1'], 'New BSD']]
      end

      context 'with license names' do
        it_parses 'LicenseRef-23 OR MIT', [:or, 'LicenseRef-23', 'MIT']
        it_parses 'DocumentRef-spdx-tool-1.2:LicenseRef-MIT-Style-2 AND MIT', [:and, 'DocumentRef-spdx-tool-1.2:LicenseRef-MIT-Style-2', 'MIT']
        it_parses 'The MIT License OR Apache License, Version 2.0', [:or, 'MIT', 'Apache 2.0']
        it_parses '(MIT License (MIT) OR Custom (see LICENSE)) AND ISC', [:and, [:or, 'MIT', 'Custom (see LICENSE)'], 'ISC']
        it_parses 'MIT OR (Modified) BSD AND ((c) Example Inc. OR ISC)', [:or, 'MIT', [:and, '(Modified) BSD', [:or, '(c) Example Inc.', 'ISC']]]
        it_parses 'COMMON DEVELOPMENT AND DISTRIBUTION LICENSE (CDDL) Version 1.0 OR MIT', [:or, 'Common Development and Distribution License 1.0', 'MIT']

        it_rejects 'MIT OR Example (a (b))'
      end

      it 'names each compound license with its part of the expression' do
        license = described_class.parse('((MIT OR ISC) AND Ruby OR WTFPL)')
        expect(license.name).to eq '((MIT OR ISC) AND Ruby OR WTFPL)'
        expect(license.sub_licenses.first.name).to eq '(MIT OR ISC) AND Ruby'
        expect(license.sub_licenses.first.sub_licenses.first.name).to eq 'MIT OR ISC'
      end

      it 'names a compound license that follows multibyte characters' do
        license = described_class.parse('Licença Pública OR MIT AND ISC')
        expect(license.sub_licenses.last.name).to eq 'MIT AND ISC'
      end

      it 'keeps the identifiers of the expression in the name' do
        expect(described_class.parse('Apache-2.0+').name).to eq 'Apache-2.0+'
        expect(described_class.parse('GPL-2.0-only WITH Example-exception').name).to eq 'GPL-2.0-only WITH Example-exception'
      end

      it 'does not change the expression' do
        expression = ' (MIT OR ISC) '
        described_class.parse(expression)
        expect(expression).to eq ' (MIT OR ISC) '
      end
    end
  end
end
