# Chargeable

Rails-first, provider-agnostic billing infrastructure for Ruby on Rails.

**Status:** v0.0.1 foundation in development. No real payment processing yet. Do not use for production billing.

## Repository

- Root: `chargeable` Rails engine and provider contracts.
- `gems/chargeable-creem`: independently packaged Creem adapter.
- `playground/`: standalone Rails reference application.
- `spec/dummy/`: minimal Rails integration test application.

## Development

Requires Ruby 4.0.x, Rails 8.1.x and Bundler. Other Ruby and Rails versions are not supported at this stage.

```sh
bundle install
bundle exec rake
bundle exec rake package
# Run outside the Bundler environment to test installed artifacts.
bash script/verify-packed-gems
cd playground
bundle install
bin/rails server
```

The playground defaults to local fake checkout. An opt-in test-mode harness is described in [Sandbox acceptance](sandbox-acceptance.md). Offline acceptance does not establish live sandbox or production readiness.

See [ADR-0001](../adr/0001-rails-first.md), the [module map](../architecture/module-map.md), and [roadmap](../planning/roadmap.md).

No gems have been published as part of this change.

## CI policy

CI uses the latest available patch release in the Ruby 4.0 and Rails 8.1 series. Quick checks run first (whitespace, Ruby and shell syntax), followed by unit and provider-contract specs, the complete spec suite, playground boot, and independent gem packaging and installation. A failed stage blocks later stages; new pushes cancel superseded runs. No compatibility matrix is maintained until additional versions are explicitly supported.
