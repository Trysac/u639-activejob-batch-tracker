# frozen_string_literal: true

require "spec_helper"

RSpec.describe "batch counting against a simple model" do
  let(:rng) { Random.new(20_240_607) }
  let(:recorder) { Trysac::ActivejobBatchTracker::BatchTracker::Recorder }

  def random_round
    adapter.enqueued_jobs.clear
    size = rng.rand(1..6)
    batch = start_batch(Jobs::OkJob, size, on_complete: Jobs::CompleteJob)
    model = apply_outcomes(batch)
    [batch.reload, model, size]
  end

  def apply_outcomes(batch)
    ids = tracker::JobRecord.where(batch_id: batch.id).pluck(:job_id)
    model = {}
    rng.rand(0..12).times do
      id = ids.fetch(rng.rand(ids.size))
      outcome = finish_random(batch, id)
      model[id] ||= outcome
    end
    model
  end

  def finish_random(batch, id)
    outcome = rng.rand(2).zero? ? "completed" : "failed"
    recorder.finish(batch.id, id, outcome)
    outcome
  end

  it "counts each job once, however outcomes repeat" do
    30.times do
      batch, model, size = random_round
      expect([batch.completed, batch.failed]).to eq([model.values.count("completed"), model.values.count("failed")])
      expect(enqueued(Jobs::CompleteJob).size).to eq(model.size == size ? 1 : 0)
    end
  end
end
