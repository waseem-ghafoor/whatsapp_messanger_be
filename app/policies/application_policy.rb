class ApplicationPolicy
  # `user` here is a PunditContext, not a raw User record.
  attr_reader :user, :record

  def initialize(user, record)
    @user   = user
    @record = record
  end

  def index?    = false
  def show?     = owned?
  def create?   = false
  def new?      = create?
  def update?   = owned?
  def edit?     = update?
  def destroy?  = owned?

  class Scope
    def initialize(user, scope)
      @user  = user
      @scope = scope
    end

    def resolve
      @scope.none
    end

    private

    attr_reader :user, :scope
  end

  private

  def owned?
    record.respond_to?(:owned_by?) ? record.owned_by?(user.organization) : false
  end
end
