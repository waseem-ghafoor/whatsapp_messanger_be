class Broadcast < ApplicationRecord
  belongs_to :organization
  belongs_to :user
  belongs_to :messaging_account
  belongs_to :message_template, optional: true
  has_many :broadcast_recipients, dependent: :destroy
  has_many :contacts, through: :broadcast_recipients

  STATUSES = %w[draft scheduled running paused completed cancelled].freeze

  enum :status, {
    draft: "draft",
    scheduled: "scheduled",
    running: "running",
    paused: "paused",
    completed: "completed",
    cancelled: "cancelled"
  }

  validates :name, presence: true
  validates :status, inclusion: { in: STATUSES }
  validate  :account_belongs_to_organization
  validate  :template_belongs_to_account

  scope :for_org, ->(org) { where(organization: org) }
  scope :due,     -> { scheduled.where(scheduled_at: ..Time.current) }

  def owned_by?(org)
    organization_id == org.id
  end

  # Share of recipients that have left the send queue (sent, failed or skipped).
  def progress_percent
    return 0 if total_recipients.zero?
    ((sent_count + failed_count + skipped_count).to_f / total_recipients * 100).round.clamp(0, 100)
  end

  # Recomputes counters from recipient rows. Counting beats incrementing:
  # status webhooks arrive out of order and retried jobs would double-count.
  def refresh_counters!
    counts = broadcast_recipients.group(:status).count
    update_columns(
      total_recipients: counts.values.sum,
      sent_count:       counts.values_at("sent", "delivered", "read").compact.sum,
      delivered_count:  counts.values_at("delivered", "read").compact.sum,
      read_count:       counts.fetch("read", 0),
      failed_count:     counts.fetch("failed", 0),
      skipped_count:    counts.fetch("skipped", 0),
      updated_at:       Time.current
    )
  end

  def pause!(reason)
    update!(status: :paused, pause_reason: reason, paused_at: Time.current)
  end

  private

  def account_belongs_to_organization
    return unless messaging_account && organization_id
    return if messaging_account.organization_id == organization_id

    errors.add(:messaging_account_id, "is not part of this organization")
  end

  def template_belongs_to_account
    return unless message_template && messaging_account_id
    return if message_template.messaging_account_id == messaging_account_id

    errors.add(:message_template_id, "belongs to a different WhatsApp account")
  end
end
