class RoutingRulePolicy < ApplicationPolicy
  def index?   = true
  def show?    = owned?
  def create?  = admin_or_above?
  def update?  = admin_or_above? && owned?
  def destroy? = admin_or_above? && owned?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_org(user.organization)
    end
  end

  private

  def admin_or_above?
    user.admin?
  end
end
