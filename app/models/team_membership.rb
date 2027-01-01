class TeamMembership < ApplicationRecord
  belongs_to :team
  belongs_to :user

  validates :user_id, uniqueness: { scope: :team_id }
  validate :user_belongs_to_team_organization

  private

  def user_belongs_to_team_organization
    return unless team && user
    return if Membership.exists?(organization_id: team.organization_id, user_id: user_id)

    errors.add(:user, "is not a member of this organization")
  end
end
