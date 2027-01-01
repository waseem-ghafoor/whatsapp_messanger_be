class MessagingAccountPolicy < ApplicationPolicy
  def index?            = true
  def create?           = true
  def show?             = owned?
  def update?           = owned?
  def destroy?          = owned?
  def remove?           = owned?
  def test_connection?  = owned?
  def setup_webhook?    = owned?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.for_owner(user.organization)
    end
  end
end
