class MessageTemplatePolicy < ApplicationPolicy
  def index?   = true
  def show?    = member_of_org?
  def create?  = !viewer?
  def update?  = !viewer? && member_of_org?
  def destroy? = admin_or_above? && member_of_org?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_org(user.organization)
    end
  end

  private

  def member_of_org?
    record.messaging_account&.organization_id == user.organization.id
  end

  def viewer?
    user.viewer?
  end

  def admin_or_above?
    user.admin?
  end
end
