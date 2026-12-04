# Wrapper passed to Pundit as `pundit_user` so policies receive both the
# authenticated User and their current Organization in a single object.
#
# `user`         — the authenticated User record (for identity / audit)
# `organization` — the Organization being acted on behalf of
# `membership`   — the Membership row that ties user to organization
PunditContext = Struct.new(:user, :organization, :membership) do
  def owner?  = membership&.owner?
  def admin?  = membership&.admin? || membership&.owner?
  def member? = membership.present?
  def viewer? = membership&.role == "viewer"
  def role    = membership&.role
  def id      = user&.id
end
