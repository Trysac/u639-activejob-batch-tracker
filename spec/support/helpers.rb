# frozen_string_literal: true

# Helpers shared by the specs.
module BatchHelpers
  def tracker
    Trysac::ActivejobBatchTracker::BatchTracker
  end

  def adapter
    ActiveJob::Base.queue_adapter
  end

  def enqueued(klass)
    adapter.enqueued_jobs.select { |entry| entry["job_class"] == klass.name }
  end

  def drain(klass)
    loop do
      entries = enqueued(klass)
      break if entries.empty?

      adapter.enqueued_jobs.reject! { |entry| entries.include?(entry) }
      entries.each { |entry| ActiveJob::Base.execute(entry) }
    end
  end

  def start_batch(job_class, count, **callbacks)
    tracker.start(description: "spec", **callbacks) do |batch|
      count.times { |index| batch.enqueue(job_class, index) }
    end
  end

  def job_states
    tracker::JobRecord.order(:id).pluck(:state)
  end

  def run_concurrently(entries)
    ready = Queue.new
    go = false
    threads = entries.map { |entry| concurrent_thread(entry, ready) { go } }
    entries.size.times { ready.pop }
    go = true
    threads.each(&:join)
  end

  def concurrent_thread(entry, ready)
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        ready << true
        Thread.pass until yield
        ActiveJob::Base.execute(entry)
      end
    end
  end

  def wait_until(timeout: 10)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    until yield
      raise "timed out" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.01
    end
  end
end
