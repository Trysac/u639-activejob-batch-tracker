# frozen_string_literal: true

module Trysac
  module ActivejobBatchTracker
    module BatchTracker
      # One tracked job of a batch: its Active Job id and its state (pending, completed or failed). No arguments.
      class JobRecord < ActiveRecord::Base
        self.table_name = "batch_tracker_jobs"
      end
    end
  end
end
