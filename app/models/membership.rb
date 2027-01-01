class Membership < ApplicationRecord
  ROLES = %w[owner admin member viewer].freeze

  belongs_to :organization
  belongs_to :user

  enum :role, { owner: "owner", admin: "admin", member: "member", viewer: "viewer" }

  validates :role,    inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :organization_id,
                                    message: "is already a member of this organization" }

  # A removed member must stop receiving live updates at once.
  after_destroy_commit :disconnect_user

  scope :owners,  -> { where(role: "owner") }
  scope :admins,  -> { where(role: "admin") }
  scope :members, -> { where(role: "member") }

  private

  def disconnect_user
    ActionCable.server.remote_connections.where(current_user: user).disconnect if user
  rescue StandardError => e
    Rails.logger.error("[realtime] disconnect user_id=#{user_id} error=#{e.class}: #{e.message}")
  end
end
