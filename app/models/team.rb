class Team < ApplicationRecord
  STRATEGIES = %w[manual round_robin load_balanced].freeze

  belongs_to :organization
  has_many :team_memberships, dependent: :destroy
  has_many :users, through: :team_memberships
  has_many :conversations, dependent: :nullify

  validates :name, presence: true, uniqueness: { scope: :organization_id }
  validates :assignment_strategy, inclusion: { in: STRATEGIES }

  scope :for_org, ->(org) { where(organization: org) }

  def owned_by?(org)
    organization_id == org.id
  end

  def member?(user)
    team_memberships.exists?(user_id: user.id)
  end
end
