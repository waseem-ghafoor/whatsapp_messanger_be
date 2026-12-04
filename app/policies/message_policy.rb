class MessagePolicy < ApplicationPolicy
  def index?   = true
  def show?    = owned?
  def create?  = true
  def update?  = owned?
  def destroy? = owned?

  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.joins(:messaging_account)
           .where(messaging_accounts: { organization: user.organization })
    end
  end

  private

  def owned?
    record.messaging_account.owned_by?(user.organization)
  end
end
