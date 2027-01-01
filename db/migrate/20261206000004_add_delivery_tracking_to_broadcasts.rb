# WA-019: broadcast sending. Per-recipient delivery tracking and pause support.
class AddDeliveryTrackingToBroadcasts < ActiveRecord::Migration[8.0]
  def change
    change_table :broadcasts, bulk: true do |t|
      t.integer  :delivered_count, default: 0, null: false
      t.integer  :read_count,      default: 0, null: false
      t.integer  :skipped_count,   default: 0, null: false
      t.string   :pause_reason
      t.datetime :paused_at
    end

    change_table :broadcast_recipients, bulk: true do |t|
      t.jsonb    :variables, default: {}, null: false
      t.datetime :sent_at
      t.datetime :delivered_at
      t.datetime :read_at
    end

    add_index :broadcast_recipients, %i[broadcast_id status]
    add_index :broadcasts, %i[status scheduled_at]
  end
end
