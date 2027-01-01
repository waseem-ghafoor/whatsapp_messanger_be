class TeamPolicy < ApplicationPolicy
  def index?   = true
  def show?    = owned?
  def create?  = user.admin?
  def update?  = user.admin? && owned?
  def destroy? = user.admin? && owned?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_org(user.organization)
    end
  end
end
