# frozen_string_literal: true

require "spec_helper"

RSpec.describe Trysac::ActivejobBatchTracker::BatchTracker do
  let(:ok_job) { Jobs::OkJob }

  it "raises BatchTracker::ClosedBatch for a discard_on job added after start" do
    batch = tracker.start(description: "mail") { |b| b.enqueue(Jobs::DiscardJob) }
    expect { batch.enqueue(Jobs::DiscardJob) }.to raise_error(tracker::ClosedBatch)
  end

  it "does not enqueue with BatchTracker.start(description: 'mail') { |b| b.enqueue(MailJob, 1) } when it raises" do
    expect do
      tracker.start(description: "mail") do |b|
        b.enqueue(Jobs::MailJob, 1)
        raise "boom"
      end
    end.to raise_error("boom")
    expect(adapter.enqueued_jobs.size).to eq(0)
  end

  it "requires a block" do
    expect { tracker.start(description: "x") }.to raise_error(tracker::InvalidInput) { |e|
      expect(e.code).to eq("invalid_input")
    }
  end

  it "rejects a bad description" do
    expect { tracker.start(description: 5) { nil } }.to raise_error(tracker::InvalidInput)
    expect { tracker.start(description: "x" * 201) { nil } }.to raise_error(tracker::InvalidInput)
  end

  it "rejects a callback that is not a named Active Job class" do
    expect { tracker.start(on_complete: "Jobs::CompleteJob") { nil } }.to raise_error(tracker::InvalidInput)
    expect { tracker.start(on_complete: Class.new(ActiveJob::Base)) { nil } }.to raise_error(tracker::InvalidInput)
  end

  it "rejects a job class that is not tracked" do
    expect { tracker.start { |b| b.enqueue(Jobs::CompleteJob, 1) } }.to raise_error(tracker::InvalidInput)
  end

  it "limits the jobs of a batch" do
    stub_const("Trysac::ActivejobBatchTracker::BatchTracker::MAX_JOBS", 1)
    expect { start_batch(ok_job, 2) }.to raise_error(tracker::InvalidInput, /at most 1 jobs/)
    expect(tracker::Batch.count).to eq(0)
  end

  it "rejects an invalid older_than" do
    expect { tracker.prune(older_than: "7") }.to raise_error(tracker::InvalidInput)
  end

  it "reports a block that rolls the transaction back" do
    expect { tracker.start { raise ActiveRecord::Rollback } }.to raise_error(tracker::Error)
    expect(tracker::Batch.count).to eq(0)
  end

  it "gives errors a stable code and a short message" do
    expect(tracker::Error.new("x" * 500).message.length).to eq(200)
    expect([tracker::Error.new.code, tracker::ClosedBatch.new.code]).to eq(%w[batch_tracker_error closed_batch])
  end

  it "counts a job refused at enqueue time as failed" do
    batch = start_batch(Jobs::RefusedJob, 1, on_failure: Jobs::FailureJob)
    expect([batch.failed, batch.ended?]).to eq([1, true])
    expect(enqueued(Jobs::FailureJob).size).to eq(1)
  end

  it "ignores a tracked job that was not enqueued in a batch" do
    expect(ok_job.perform_now(1)).to be_nil
    expect(ok_job.new(1).serialize).not_to have_key("batch_tracker_batch_id")
    expect(tracker::Tracked.settle(Object.new, "completed")).to be_nil
  end

  it "ignores unknown batches and rejects unknown outcomes" do
    expect(tracker::Recorder.fire_callbacks(0)).to be_nil
    expect { tracker::Recorder.finish(1, "x", "bogus") }.to raise_error(KeyError)
  end
end
