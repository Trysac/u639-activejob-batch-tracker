# activejob-batch-tracker

Groups Active Job jobs in batches with progress, success, failure and completion callbacks, on any queue adapter. Sending 500 emails and running something at the end needs counters that break when two jobs finish at once. This gem keeps the batch in the database, counts each job once, and enqueues each callback one time, even when two jobs end at the same moment.

## Install

The package is not published to RubyGems yet. Install it from the repository:

```ruby
gem 'u639-activejob-batch-tracker', git: 'https://github.com/Trysac/u639-activejob-batch-tracker'
```

Create the two tables with the package migration by inheriting from it in an application migration:

```ruby
class CreateBatchTracker < Trysac::ActivejobBatchTracker::BatchTracker::Migration; end
```

Requires Ruby 4.0 or later, Active Job and Active Record 8.1, and the standard library only.

## Usage

```ruby
require 'trysac/activejob_batch_tracker'
ActiveRecord::Base.establish_connection(adapter: 'sqlite3', database: ':memory:')
ActiveRecord::Migration.verbose = false
ActiveJob::Base.queue_adapter = :test
tracker = Trysac::ActivejobBatchTracker::BatchTracker
tracker::Migration.migrate(:up)
class MailJob < ActiveJob::Base; include Trysac::ActivejobBatchTracker::BatchTracker::Tracked; def perform(_id); end; end
batch = tracker.start(description: 'mail') { |b| b.enqueue(MailJob, 1) }
puts batch.label
```

## Public API

- `BatchTracker.start(description:, on_success:, on_failure:, on_complete:) { |batch| ... }` opens a batch, lets the block add jobs with `batch.enqueue(JobClass, *args)`, closes it and enqueues the jobs. Callbacks are Active Job classes that receive the batch id.
- `BatchTracker::Batch#label` returns the counter as `completed/total`, for example `0/3`.
- `BatchTracker::Batch#progress` returns the share of ended jobs, rounded to 2 decimals.
- `BatchTracker::Tracked` is included in job classes. It records the job as completed after a successful run, and as failed when it is discarded with `discard_on` or when its `retry_on` attempts are used up.
- `BatchTracker.prune(older_than:)` deletes ended batches and their job rows, and returns their number. Example: `tracker.prune(older_than: 7.days)`.
- `BatchTracker::ClosedBatch` is raised when a job is added to a closed batch.

If the block passed to `start` raises, the batch is rolled back and no job is enqueued. An empty batch completes at once and enqueues `on_complete`. A job that raises without `retry_on` or `discard_on` stays pending, and the queue may retry it. The batch stores no job arguments.

If enqueueing one of the jobs raises, for example because an argument cannot be serialized, that job counts as failed, the other jobs are still enqueued, and `start` raises the first error at the end. The batch stays in the database and its callbacks are enqueued as usual.

## Limits

- Batch size is limited to 10,000 jobs, and the description to 200 characters.
- Callbacks are enqueued after the claim commits. A crash between the claim and the enqueue loses that callback, so delivery is at most once.
- Nested batches, a web page and cancelling running jobs are not supported.
- Only SQLite was tested. PostgreSQL and MySQL were not tested.

For the threat model and the security limits, see [docs/SECURITY.md](docs/SECURITY.md).

## How to verify

```sh
bundle install
bundle exec rspec
ruby scripts/check.rb
```
