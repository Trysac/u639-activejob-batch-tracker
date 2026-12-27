# Testing

## Running

```sh
bundle exec rspec        # specs, property specs included
ruby scripts/check.rb    # every gate, as CI runs it
```

## What the specs cover

- Batch progress and labels, success and failure callbacks, and the `on_complete` callback, with real Active Job and Active Record on SQLite, using the `:test` and `:async` adapters and the package migration.
- Retried jobs that succeed on a later attempt count once, and discarded jobs count as failed.
- Duplicate delivery of the same job does not change the counters.
- Two threads that end the last jobs together enqueue one `on_complete`. The thread test uses a SQLite file in a temporary folder with a busy timeout.
- Adding jobs to a closed batch raises `BatchTracker::ClosedBatch`, and an empty batch completes at once.
- A raising `start` block enqueues nothing.
- The batch tables do not contain job arguments.
- `BatchTracker.prune` deletes ended batches only and returns their number.

## Policy

- Specs exercise the public API and assert returned values, raised errors and their messages.
- Specs use no network and no remote service.
- Each bug fix starts with a failing spec that reproduces it.
- Line coverage of `lib/` is measured by SimpleCov and the gate fails below 80 %.

## Layout

Specs live in `spec/`, mirroring `lib/` (`spec/trysac/activejob_batch_tracker/*_spec.rb`), and start with `require "spec_helper"`. Fixtures go in `spec/fixtures/`.
