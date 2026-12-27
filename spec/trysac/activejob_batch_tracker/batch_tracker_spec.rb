# frozen_string_literal: true

require "spec_helper"

RSpec.describe Trysac::ActivejobBatchTracker::BatchTracker do
  let(:ok_job) { Jobs::OkJob }

  it "moves a batch of 3 jobs from 0/3 to 3/3 and rounds progress" do
    batch = start_batch(ok_job, 3)
    expect([batch.label, batch.progress]).to eq(["0/3", 0.0])
    expected = [["1/3", 0.33], ["2/3", 0.67], ["3/3", 1.0]]
    enqueued(ok_job).zip(expected).each do |entry, (label, progress)|
      ActiveJob::Base.execute(entry)
      batch.reload
      expect([batch.label, batch.progress]).to eq([label, progress])
    end
    expect(batch).to be_successful
  end

  it "enqueues on_success once when the 3 jobs work" do
    start_batch(ok_job, 3, on_success: Jobs::SuccessJob, on_complete: Jobs::CompleteJob)
    drain(ok_job)
    expect(enqueued(Jobs::SuccessJob).size).to eq(1)
    expect(enqueued(Jobs::CompleteJob).size).to eq(1)
  end

  it "never enqueues on_success when one fails for good" do
    batch = tracker.start(description: "mixed", on_success: Jobs::SuccessJob) do |b|
      b.enqueue(ok_job, 1)
      b.enqueue(ok_job, 2)
      b.enqueue(Jobs::DiscardJob)
    end
    drain(ok_job)
    drain(Jobs::DiscardJob)
    expect(enqueued(Jobs::SuccessJob)).to be_empty
    expect(batch.reload.failed).to eq(1)
  end

  it "counts a retry_on that works on the second attempt once, as completed" do
    batch = start_batch(Jobs::FlakyJob, 1, on_complete: Jobs::CompleteJob)
    drain(Jobs::FlakyJob)
    expect([batch.reload.completed, batch.failed, batch.total]).to eq([1, 0, 1])
    expect(job_states).to eq(["completed"])
    expect(enqueued(Jobs::CompleteJob).size).to eq(1)
  end

  it "counts discarded and exhausted jobs as failed with on_failure at the first failure" do
    batch = tracker.start(description: "failing", on_failure: Jobs::FailureJob, on_complete: Jobs::CompleteJob) do |b|
      b.enqueue(Jobs::DiscardJob)
      b.enqueue(Jobs::AlwaysFailJob)
      b.enqueue(ok_job, 1)
    end
    drain(Jobs::DiscardJob)
    expect([enqueued(Jobs::FailureJob).size, enqueued(Jobs::CompleteJob).size]).to eq([1, 0])
    [Jobs::AlwaysFailJob, ok_job].each { |klass| drain(klass) }
    counts = [batch.reload.failed, batch.completed, enqueued(Jobs::FailureJob).size, enqueued(Jobs::CompleteJob).size]
    expect(counts).to eq([2, 1, 1, 1])
  end

  it "keeps a job with an unhandled error pending, so a retry by the queue counts as completed" do
    batch = start_batch(Jobs::UnhandledJob, 1, on_failure: Jobs::FailureJob, on_complete: Jobs::CompleteJob)
    entry = enqueued(Jobs::UnhandledJob).first
    expect { ActiveJob::Base.execute(entry) }.to raise_error(Jobs::TransientError)
    expect([batch.reload.label, job_states, batch.ended?]).to eq(["0/1", ["pending"], false])
    Jobs::LOG << :recovered
    ActiveJob::Base.execute(entry)
    counts = [batch.reload.completed, batch.failed, enqueued(Jobs::FailureJob).size, enqueued(Jobs::CompleteJob).size]
    expect(counts).to eq([1, 0, 0, 1])
  end

  it "counts a job that cannot be serialized as failed, enqueues the others and raises the error" do
    expect do
      tracker.start(description: "bad argument", on_complete: Jobs::CompleteJob) do |b|
        [1, Object.new, 3].each { |argument| b.enqueue(ok_job, argument) }
      end
    end.to raise_error(ActiveJob::SerializationError)
    drain(ok_job)
    batch = tracker::Batch.last
    expect([batch.completed, batch.failed, batch.ended?]).to eq([2, 1, true])
    expect(enqueued(Jobs::CompleteJob).size).to eq(1)
  end

  it "ends the batch when none of its jobs can be enqueued" do
    expect do
      tracker.start(on_complete: Jobs::CompleteJob) { |b| b.enqueue(ok_job, Object.new) }
    end.to raise_error(ActiveJob::SerializationError)
    expect([tracker::Batch.last.ended?, enqueued(Jobs::CompleteJob).size]).to eq([true, 1])
  end

  it "does not count a job twice when the queue delivers it twice" do
    batch = start_batch(ok_job, 3, on_complete: Jobs::CompleteJob)
    entries = enqueued(ok_job)
    2.times { ActiveJob::Base.execute(entries.first) }
    expect(batch.reload.label).to eq("1/3")
    entries.drop(1).each { |entry| ActiveJob::Base.execute(entry) }
    expect(batch.reload.label).to eq("3/3")
    expect(enqueued(Jobs::CompleteJob).size).to eq(1)
  end

  it "enqueues one on_complete when 2 threads end the last jobs together, repeated 50 times" do
    50.times do
      adapter.enqueued_jobs.clear
      batch = start_batch(ok_job, 3, on_complete: Jobs::CompleteJob)
      entries = enqueued(ok_job)
      adapter.enqueued_jobs.clear
      ActiveJob::Base.execute(entries.first)
      run_concurrently(entries.drop(1))
      expect(batch.reload.label).to eq("3/3")
      expect(enqueued(Jobs::CompleteJob).size).to eq(1)
    end
  end

  it "raises ClosedBatch when adding jobs to a closed batch" do
    batch = start_batch(ok_job, 1)
    expect { batch.enqueue(ok_job, 2) }.to raise_error(tracker::ClosedBatch)
    expect { tracker::Batch.create!.enqueue(ok_job, 2) }.to raise_error(tracker::ClosedBatch)
  end

  it "completes an empty batch at once and enqueues on_complete" do
    batch = tracker.start(description: "empty", on_complete: Jobs::CompleteJob) { nil }
    expect([batch.ended?, batch.progress]).to eq([true, 1.0])
    expect(enqueued(Jobs::CompleteJob).size).to eq(1)
  end

  it "enqueues nothing when the block raises" do
    expect do
      tracker.start(description: "mail") do |b|
        b.enqueue(Jobs::MailJob, 1)
        raise "boom"
      end
    end.to raise_error("boom")
    expect([adapter.enqueued_jobs.size, tracker::Batch.count, tracker::JobRecord.count]).to eq([0, 0, 0])
  end

  it "keeps no job arguments in the tables" do
    tracker.start(description: "secret") { |b| b.enqueue(ok_job, "secret-token") }
    expect(tracker::JobRecord.count).to eq(1)
    dump = [tracker::Batch, tracker::JobRecord].flat_map { |model| model.all.map(&:attributes) }.to_s
    expect(dump).not_to include("secret-token")
  end

  it "prune deletes ended batches only" do
    aged = [start_batch(ok_job, 1), tracker.start(description: "empty") { nil }]
    drain(ok_job)
    tracker::Batch.where(id: aged.map(&:id)).update_all(ended_at: 8.days.ago)
    start_batch(ok_job, 1)
    tracker.start(description: "recent") { nil }
    expect(tracker.prune(older_than: 7.days)).to eq(2)
    expect([tracker::Batch.count, tracker::JobRecord.count]).to eq([2, 1])
  end

  it "real adapters run the batch callbacks" do
    adapter.perform_enqueued_jobs = true
    adapter.perform_enqueued_at_jobs = true
    start_batch(ok_job, 2, on_success: Jobs::SuccessJob, on_complete: Jobs::CompleteJob)
    expect(Jobs::LOG.map(&:first).sort).to eq(["Jobs::CompleteJob", "Jobs::SuccessJob"])
    Jobs::LOG.clear
    run_async
  end

  def run_async
    ActiveJob::Base.queue_adapter = :async
    batch = start_batch(ok_job, 2, on_success: Jobs::SuccessJob, on_complete: Jobs::CompleteJob)
    wait_until { Jobs::LOG.map(&:first).sort == ["Jobs::CompleteJob", "Jobs::SuccessJob"] }
    expect(batch.reload.label).to eq("2/2")
  ensure
    adapter.shutdown if adapter.respond_to?(:shutdown)
  end
end
