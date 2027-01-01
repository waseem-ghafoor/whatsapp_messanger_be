class BroadcastRecipient < ApplicationRecord
  belongs_to :broadcast
  belongs_to :contact
  belongs_to :message, optional: true

  # pending  — not yet handed to the send pipeline
  # queued   — Message created, waiting for the provider to accept it
  # sent/delivered/read/failed — mirrors the Message status from Meta webhooks
  # skipped  — never sent (opted out, invalid number, missing variable)
  STATUSES = %w[pending queued sent delivered read failed skipped].freeze

  enum :status, STATUSES.index_with(&:itself)

  validates :status, inclusion: { in: STATUSES }

  # Copies the linked Message's status onto this row and refreshes the
  # broadcast counters. Called from Message after every status change.
  def sync_from_message!(message)
    new_status = message.status.to_s
    return unless %w[sent delivered read failed].include?(new_status)

    attrs = { status: new_status }
    attrs[:sent_at]       = message.sent_at || Time.current if new_status != "failed" && sent_at.nil?
    attrs[:delivered_at]  = message.delivered_at if message.delivered_at
    attrs[:read_at]       = message.read_at if message.read_at
    attrs[:error_message] = message.error_message.to_s.truncate(255) if new_status == "failed"
    update!(attrs)
    broadcast.refresh_counters!
  end
end
