## Release

The [Release workflow](../.github/workflows/release.yml) publishes the gem to rubygems.org and the image to `ghcr.io/sparklemotion/license_finder`. Do not run `rake release` locally.

1. Update `VERSION` and `CHANGELOG.md`, commit to `main`, push `main`, and wait for CI to pass on that commit.
2. Tag that commit and push only that tag: `git tag v7.2.2 && git push origin v7.2.2`.
3. Approve the `release` deployment in the workflow run.

If the run fails after the gem is on rubygems.org, choose "Re-run failed jobs" and approve again if asked. The workflow skips the gem push and publishes the image.

Never move or re-push a tag once its version is on rubygems.org. To fix a release, release a new version.
