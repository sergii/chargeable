# Chargeable

Rails-first, provider-agnostic billing infrastructure for Ruby on Rails.

**Status:** v0.0.1 foundation in development. No real payment processing yet. Do not use for production billing.

## Repository

- Root: `chargeable` Rails engine and provider contracts.
- `gems/chargeable-creem`: independently packaged Creem adapter skeleton.
- `playground/`: standalone Rails reference application.
- `spec/dummy/`: minimal Rails integration test application.

## Development

Requires Ruby 3.3+ and Bundler. The proposed Rails compatibility range is 7.2 through 8.x; CI tests selected versions, not every version in that range.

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

The playground exposes a local fake checkout demonstration, never a real payment. The Creem adapter deliberately reports no supported capabilities until its API integration is implemented.

See [ADR-0001](docs/adr/0001-rails-first.md) the [module map](docs/architecture/module-map.md), and [roadmap](ROADMAP.md).

No gems have been published as part of this change.
