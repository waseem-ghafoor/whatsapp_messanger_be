class MessageTemplatePolicy < ApplicationPolicy
  def index?   = true
  def show?    = member_of_org?

  # Members and above (not viewers) can create / submit
  def create?  = !viewer? && org_member?
  def update?  = !viewer? && member_of_org?
  def destroy? = admin_or_above? && member_of_org?

  # Submit to Meta: non-viewers only
  def submit?  = !viewer? && member_of_org?

  # Sync & media upload: same as create
  def sync?    = !viewer? && org_member?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_org(user.organization)
    end
  end

  private

  def member_of_org?
    record.messaging_account&.organization_id == user.organization.id
  end

  def org_member?
    user.member?
  end

  def viewer?
    user.viewer?
  end

  def admin_or_above?
    user.admin?
  end
end
