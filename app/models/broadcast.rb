class Broadcast < ApplicationRecord
  belongs_to :organization
  belongs_to :user
  belongs_to :messaging_account
  has_many :broadcast_recipients, dependent: :destroy
  has_many :contacts, through: :broadcast_recipients

  STATUSES = %w[draft scheduled running completed cancelled].freeze

  enum :status, {
    draft: "draft",
    scheduled: "scheduled",
    running: "running",
    completed: "completed",
    cancelled: "cancelled"
  }

  validates :name, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :for_org, ->(org) { where(organization: org) }

  def owned_by?(org)
    organization_id == org.id
  end

  def progress_percent
    return 0 if total_recipients.zero?
    ((sent_count + failed_count).to_f / total_recipients * 100).round
  end
end
