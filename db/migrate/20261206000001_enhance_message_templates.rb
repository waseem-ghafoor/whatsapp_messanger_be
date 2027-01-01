class EnhanceMessageTemplates < ActiveRecord::Migration[8.0]
  def change
    change_table :message_templates do |t|
      # Wider lifecycle status (draft, paused, disabled, in_appeal, etc.)
      t.change_default :status, from: "pending", to: "draft"

      # Variable naming convention
      t.string  :parameter_format, default: "positional", null: false
      t.string  :sub_category

      # Approval lifecycle fields
      t.string   :rejection_reason
      t.string   :quality_score
      t.string   :previous_category
      t.datetime :submitted_at
      t.datetime :approved_at
      t.datetime :last_edited_at
      t.integer  :edit_count_30d, default: 0, null: false

      # Created by
      t.references :created_by, type: :uuid, foreign_key: { to_table: :users }, null: true
    end
  end
end
