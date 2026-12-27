# frozen_string_literal: true

module Trysac
  module ActivejobBatchTracker
    module BatchTracker
      # Creates the two tables of the tracker. Run it with `Migration.migrate(:up)` or inherit from it in an
      # application migration that inherits from this class.
      class Migration < ActiveRecord::Migration[8.1]
        # Creates (or drops, when reverted) the batch and job tables.
        def change
          create_table(:batch_tracker_batches) do |t|
            counter_columns(t)
            callback_columns(t)
            t.datetime :ended_at
            t.timestamps
          end
          add_index :batch_tracker_batches, :ended_at
          create_jobs
        end

        private

        def counter_columns(table)
          table.string :description, limit: 200
          table.integer :total, null: false, default: 0
          table.integer :completed, null: false, default: 0
          table.integer :failed, null: false, default: 0
          table.boolean :closed, null: false, default: false
        end

        def callback_columns(table)
          table.string :on_success
          table.string :on_failure
          table.string :on_complete
          table.boolean :success_enqueued, null: false, default: false
          table.boolean :failure_enqueued, null: false, default: false
          table.boolean :complete_enqueued, null: false, default: false
        end

        def create_jobs
          create_table(:batch_tracker_jobs) do |t|
            t.bigint :batch_id, null: false
            t.string :job_id, null: false
            t.string :state, null: false, default: "pending"
          end
          add_index :batch_tracker_jobs, %i[batch_id job_id], unique: true
        end
      end
    end
  end
end
