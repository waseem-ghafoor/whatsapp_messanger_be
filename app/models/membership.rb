class Membership < ApplicationRecord
  ROLES = %w[owner admin member viewer].freeze

  belongs_to :organization
  belongs_to :user

  enum :role, { owner: "owner", admin: "admin", member: "member", viewer: "viewer" }

  validates :role,    inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :organization_id,
                                    message: "is already a member of this organization" }

  scope :owners,  -> { where(role: "owner") }
  scope :admins,  -> { where(role: "admin") }
  scope :members, -> { where(role: "member") }
end
