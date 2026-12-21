# Contributing

## TL;DR

* Fork the project from https://github.com/sparklemotion/license_finder
* Create a feature branch.
* Make your feature addition or bug fix. Please make sure there is appropriate test coverage.
* Rebase on top of main.
* Send a pull request with commit messages tagged with an entry specified here: https://keepachangelog.com/en/1.0.0/.

## Running Tests

The tests need every package manager that License Finder supports, so run them in the toolchain image. It is the `ci` stage of the `Dockerfile`: the `toolchain` stage plus the JVM dependencies that the tests download.

```
docker build --target ci -t license_finder-toolchain .
docker run --rm -it -v "$PWD:/LicenseFinder" -w /LicenseFinder -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/LicenseFinder license_finder-toolchain bin/ci
```

The `GIT_CONFIG_*` variables let git, which runs as root in the container, read your checkout.
`bin/ci` runs `bin/setup`, then the unit tests (`rake spec`) and the feature tests (`rake features`).
`bin/ci spec` runs only the unit tests, and `bin/ci features` only the feature tests.
CI runs the feature tests in parallel shards, which `features/shards.yml` defines; `bin/ci features SHARD` runs one of them.
A feature test tagged `macos` or `windows` runs only on that OS. CI runs those in the `features (macos)` and `features (windows)` jobs, with `rspec --tag macos features/features` or `rspec --tag windows features/features`.

The image runs License Finder on its own Ruby. To run the tests on another Ruby, install it with mise:

```
docker run --rm -it -v "$PWD:/LicenseFinder" -w /LicenseFinder -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/LicenseFinder license_finder-toolchain mise exec ruby@3.4 -- bin/ci spec
```

## Useful Tips

To build the docker image simply call `docker build .` or explicitly pass the `Dockerfile`. Prebuilt images
are at [ghcr.io/sparklemotion/license_finder](https://github.com/sparklemotion/license_finder/pkgs/container/license_finder).

To launch the docker image and interact with it via bash:
```
docker run -v $PWD:/scan -it ghcr.io/sparklemotion/license_finder /bin/bash -l

```
`-v $PWD:/scan` will mount the current working directory to the /scan path.

## Adding Package Managers

There are a few steps to adding a new package manager.
The main things which need to be implemented are mentioned in [Package Manager](https://github.com/sparklemotion/license_finder/blob/main/lib/license_finder/package_manager.rb).

[Here](https://github.com/sparklemotion/license_finder/compare/v2.0.0...v2.0.1) is how
support was added for `rebar`, an `erlang` package manager.

There are feature tests and unit tests for each currently supported package manager.
* [Feature test example](https://github.com/sparklemotion/license_finder/blob/main/features/features/package_managers/gvt_spec.rb)
* [Unit test example](https://github.com/sparklemotion/license_finder/blob/main/spec/lib/license_finder/package_managers/gvt_spec.rb)

## Adding Licenses

Add new licenses to `lib/license_finder/license/definitions.rb`.  There are
existing tools for matching licenses; see, for example, the MIT license, which
can be detected in many different ways.


## Adding Reports

If you need `license_finder` to output additional package data, consider
submitting a pull request which adds new columns to
`lib/license_finder/reports/csv_report.rb`.

It is also possible to generate a custom report from an ERB template.  Use this
[example](https://github.com/sparklemotion/license_finder/blob/main/examples/custom_erb_template.rb) as a starting
point.  These reports will have access to the helpers in
[`LicenseFinder::ErbReport`](https://github.com/sparklemotion/license_finder/blob/main/lib/license_finder/reports/erb_report.rb).

If you need a report with more detailed data or in a different format, we
recommend writing a custom ruby script.  This
[example](https://github.com/sparklemotion/license_finder/blob/main/examples/extract_license_data.rb) will get you
started.

If you come up with something useful, consider posting it to the Google Group
[license-finder@googlegroups.com](license-finder@googlegroups.com).


## Development Dependencies

To successfully run the test suite, you will need the following installed:
- NPM (requires Node)
- Yarn (requires Node)
- PNPM (requires Node)
- Bower (requires Node and NPM)
- Maven (requires Java)
- Gradle (requires Java)
- Pip (requires python)
- Rebar (requires erlang)
- GoDep, GoWorkspace, Glide, Dep, and Gvt (requires golang)
- CocoaPods (requires ruby)
- Bundler (requires ruby)
- Carthage (requires homebrew)
- Mix (requires Elixir)
- Conan
- NuGet
- dotnet
- Conda (requires python)

The [LicenseFinder docker image](https://github.com/sparklemotion/license_finder/pkgs/container/license_finder) already contains these dependencies.

If you run `rake check_dependencies`, you'll see exactly which package managers you're missing.

### Python

For the python dependency tests you will want to have virtualenv
installed, to allow pip to work without sudo. For more details, see
this [post on virtualenv][].

  [post on virtualenv]: http://hackercodex.com/guide/python-development-environment-on-mac-osx/#virtualenv

You'll need a pip version >= 6.0.

### JRuby

If you're running the test suite with jruby, you're probably going to
want to set up some environment variables:

```
JAVA_OPTS='-client -XX:+TieredCompilation -XX:TieredStopAtLevel=1' JRUBY_OPTS='-J-Djruby.launch.inproc=true'
```

### Gradle

You'll need Gradle 7 or later.

## Releasing

The [Release workflow](.github/workflows/release.yml) publishes the gem to rubygems.org and the image to `ghcr.io/sparklemotion/license_finder`. Do not run `rake release` locally.

1. Update `VERSION`. In `CHANGELOG.md`, rename the `## Unreleased` heading to `## [7.2.2] / YYYY-MM-DD`. The workflow takes the release notes from this section. Commit to `main`, push `main`, and wait for CI to pass on that commit.
2. Tag that commit and push only that tag: `git tag v7.2.2 && git push origin v7.2.2`.
3. Approve the `release` deployment in the workflow run.

If the run fails after the gem is on rubygems.org, choose "Re-run failed jobs" and approve again if asked. The workflow skips the gem push and publishes the image.

Never move or re-push a tag once its version is on rubygems.org. To fix a release, release a new version.
