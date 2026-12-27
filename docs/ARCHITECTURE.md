# Architecture

`Trysac::ActivejobBatchTracker::BatchTracker` groups Active Job jobs in batches. The state lives in the database, so the library works with any Active Job queue adapter.

## Parts

- `Migration` creates `batch_tracker_batches` (counters, callback class names, flags) and `batch_tracker_jobs` (batch id, Active Job id, state). No job arguments are stored.
- `BatchTracker.start` opens a transaction, saves the batch, runs the block, which writes one row per job and buffers the jobs, closes the batch with its total, commits, and then enqueues the jobs. If the block raises, the transaction is rolled back and nothing is enqueued. If enqueueing a job raises, that job is marked failed, the rest are enqueued, and the first error is raised at the end.
- `Tracked` is included in job classes. It writes the batch id into the serialized job, marks the job completed after a successful run, and marks it failed on `discard_on` or when `retry_on` attempts are used up. It uses the `discard.active_job` and `retry_stopped.active_job` events, and not the `after_discard` hook, which Active Job also runs for an unhandled error that the queue may still retry.
- `Recorder` moves a job from `pending` to `completed` or `failed` with a conditional UPDATE, and increments the batch counter in the same transaction, so a job delivered twice is counted once.
- Each callback is claimed with `UPDATE ... WHERE flag = false`, so when two threads end the last jobs together, only one callback is enqueued.
- `BatchTracker.prune` deletes ended batches older than the given duration, together with their job rows, in slices.

## Decisions and limits

- Callbacks are enqueued after the claim commits. A crash between the claim and the enqueue loses that callback, so delivery is at most once.
- A job that raises without `retry_on` or `discard_on` stays pending.
- Nested batches, a web page and cancelling running jobs are out of scope.
- Only SQLite was tested. PostgreSQL and MySQL were not tested.
- Limits: 10,000 jobs per batch, 200 characters per description.
