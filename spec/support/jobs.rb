# frozen_string_literal: true

# Job classes of the specs, bound to constants so Active Job can serialize and load them.
module Jobs
  TRACKER = Trysac::ActivejobBatchTracker::BatchTracker
  LOG = Array.new(0)
  class TransientError < StandardError
  end

  def self.define(name, tracked: true, &body)
    klass = Class.new(ActiveJob::Base)
    klass.include(TRACKER::Tracked) if tracked
    const_set(name, klass)
    klass.class_eval(&body) if body
    klass
  end

  define(:OkJob) { def perform(*) = nil }
  define(:MailJob) { def perform(*) = nil }

  define(:FlakyJob) do
    retry_on(TransientError, wait: 0, attempts: 2)

    def perform(*)
      raise TransientError, "first attempt" if executions < 2
    end
  end

  define(:AlwaysFailJob) do
    retry_on(TransientError, wait: 0, attempts: 2) { |_job, _error| nil }

    def perform(*)
      raise TransientError, "always"
    end
  end

  define(:DiscardJob) do
    discard_on ArgumentError

    def perform(*)
      raise ArgumentError, "bad"
    end
  end

  define(:UnhandledJob) do
    def perform(*)
      raise TransientError, "unhandled" if LOG.empty?
    end
  end

  define(:RefusedJob) do
    before_enqueue { throw :abort }

    def perform(*) = nil
  end

  %i[SuccessJob FailureJob CompleteJob].each do |name|
    define(name, tracked: false) { def perform(batch_id) = LOG << [self.class.name, batch_id] }
  end
end
