class User < ApplicationRecord
  include AttachmentUrl

  # Devise for core authentication, devise_token_auth for token-based API auth.
  devise :database_authenticatable, :registerable,
         :recoverable, :validatable, :confirmable

  include DeviseTokenAuth::Concerns::User
  include FullNameable

  # The "Resend email" button on the confirm-your-email screen: at most this
  # many resends, each at least CONFIRMATION_RESEND_INTERVAL after the last
  # email went out (see EmailConfirmationsController#resend).
  CONFIRMATION_MAX_RESENDS = 3
  CONFIRMATION_RESEND_INTERVAL = 5.minutes
  # Between corrections of a mistyped sign-up address.
  CONFIRMATION_EMAIL_CHANGE_INTERVAL = 1.minute

  # "Forgot password?" emails get the same limits (see PasswordResetsController):
  # the first email plus RESET_PASSWORD_MAX_RESENDS more, each
  # RESET_PASSWORD_RESEND_INTERVAL apart. The count starts over after a
  # successful reset, or RESET_PASSWORD_CYCLE after the first email.
  RESET_PASSWORD_MAX_RESENDS = CONFIRMATION_MAX_RESENDS
  RESET_PASSWORD_RESEND_INTERVAL = CONFIRMATION_RESEND_INTERVAL
  RESET_PASSWORD_CYCLE = 24.hours

  # Only the manual sign-up (Api::V1::RegistrationsController) sets this —
  # every other way a User is created (Google sign-in, which already proves
  # the address; seeds/console/tests) is confirmed on creation.
  attr_accessor :email_confirmation_required

  before_create :skip_confirmation!, unless: :email_confirmation_required, prepend: true

  # Set by the public sign-ups (email and Google): gives the new user an
  # organization they own, in the same transaction. Without one nothing in
  # the app works, since every record belongs to an organization.
  attr_accessor :personal_organization_required

  after_create :create_personal_organization!, if: :personal_organization_required

  has_one_attached :avatar

  has_many :memberships,    dependent: :destroy
  has_many :organizations,  through: :memberships

  validates :first_name, presence: true

  # devise_token_auth doesn't keep `uid` (the lookup key for
  # provider == "email") in sync with `email` on its own.
  before_save :sync_uid_with_email, if: -> { provider == "email" && email_changed? }

  def as_json(options = {})
    super.except("confirmation_resend_count", "reset_password_send_count", "reset_password_cycle_started_at")
         .merge("name" => full_name, "confirmed" => confirmed?)
  end

  # The organization the user is acting on behalf of: the first they joined
  # (normally their personal one).
  def current_organization
    memberships.includes(:organization).order(created_at: :asc).first&.organization
  end

  def create_personal_organization!
    organization = Organization.create!(name: "Personal — #{full_name.presence || email}")
    memberships.create!(organization: organization, role: "owner")
  end

  def resends_remaining
    [ CONFIRMATION_MAX_RESENDS - confirmation_resend_count, 0 ].max
  end

  def next_confirmation_resend_at
    confirmation_sent_at && confirmation_sent_at + CONFIRMATION_RESEND_INTERVAL
  end

  def reset_password_cycle_expired?
    reset_password_cycle_started_at.nil? || reset_password_cycle_started_at <= RESET_PASSWORD_CYCLE.ago
  end

  # Resends left after the first email of the current cycle.
  def reset_password_resends_remaining
    return RESET_PASSWORD_MAX_RESENDS if reset_password_cycle_expired? || reset_password_send_count.zero?

    [ RESET_PASSWORD_MAX_RESENDS - (reset_password_send_count - 1), 0 ].max
  end

  def next_reset_password_send_at
    return nil if reset_password_cycle_expired? || reset_password_sent_at.nil?

    reset_password_sent_at + RESET_PASSWORD_RESEND_INTERVAL
  end

  def avatar_url
    return nil unless avatar.attached?

    rails_blob_url(avatar, host: backend_host)
  end

  protected

  # Confirmation and password-reset emails link to the frontend's own pages
  # (/confirm-email, /reset-password) rather than Devise's backend URLs.
  def send_devise_notification(notification, *args)
    case notification
    when :confirmation_instructions then UserMailer.confirmation_email(self, args.first).deliver_later
    when :reset_password_instructions then UserMailer.reset_password_email(self, args.first).deliver_later
    else super
    end
  end

  private

  def sync_uid_with_email
    self.uid = email
  end
end
