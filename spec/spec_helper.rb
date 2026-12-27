# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "logger"
require "trysac/activejob_batch_tracker"
require_relative "support/database"
require_relative "support/jobs"
require_relative "support/helpers"

SpecDatabase.setup
ActiveJob::Base.logger = Logger.new(nil)

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end
  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end
  config.disable_monkey_patching!
  config.warnings = true
  config.order = :random
  Kernel.srand config.seed

  config.include BatchHelpers
  config.before do
    ActiveJob::Base.queue_adapter = :test
    Jobs::LOG.clear
    Trysac::ActivejobBatchTracker::BatchTracker::JobRecord.delete_all
    Trysac::ActivejobBatchTracker::BatchTracker::Batch.delete_all
  end
  config.after(:suite) { SpecDatabase.teardown }
end
