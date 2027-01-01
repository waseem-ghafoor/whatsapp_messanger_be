class MessagingAccount < ApplicationRecord
  include Owned
  include AttachmentUrl

  encrypts :credentials

  belongs_to :user
  has_one_attached :avatar
  has_many :conversations, dependent: :destroy
  has_many :messages,      dependent: :destroy
  has_many :message_templates, dependent: :destroy

  enum :channel,         { whatsapp: "whatsapp", telegram: "telegram",
                           facebook_messenger: "facebook_messenger", instagram: "instagram" }
  enum :provider,        { meta_whatsapp: "meta_whatsapp", three_sixty_dialog: "three_sixty_dialog",
                           telegram_bot: "telegram_bot",
                           meta_messenger: "meta_messenger", meta_instagram: "meta_instagram" }
  enum :status,          { pending: "pending", connected: "connected", disconnected: "disconnected", error: "error" }
  enum :webhook_status,  { unverified: "unverified", verified: "verified", failing: "failing" }

  validates :name,     presence: true
  validates :provider, presence: true
  validates :channel,  presence: true

  scope :whatsapp,            -> { where(channel: "whatsapp") }
  scope :telegram,            -> { where(channel: "telegram") }
  scope :facebook_messenger,  -> { where(channel: "facebook_messenger") }
  scope :instagram,           -> { where(channel: "instagram") }

  # Names given when the user didn't choose one. An account still carrying
  # one of these is renamed after the provider reports who it is.
  PLACEHOLDER_NAMES = [ "WhatsApp Account", "Messenger Account", "Instagram Account", "Account" ].freeze

  def placeholder_name?
    name.blank? || PLACEHOLDER_NAMES.include?(name)
  end

  # Names from the address book of the phone this number is also used on
  # (phone number => name). See Messaging::ProcessAppItem.
  def app_contact_names
    settings["app_contact_names"] || {}
  end

  def adapter
    Messaging::Registry.for(provider).tap { |a| a.account = self }
  end

  def sendable?
    connected? && credentials.present?
  end

  # Build a typed credentials object for the provider (e.g. Meta's access_token etc.)
  def credentials_object
    case provider
    when "meta_whatsapp"
      Messaging::Providers::MetaWhatsapp::Credentials.from_json(credentials)
    else
      raise "credentials_object not supported for provider: #{provider}"
    end
  end

  # The connected account's own profile picture, copied from Meta by
  # Messaging::SyncAccountAvatarJob.
  def avatar_url
    return nil unless avatar.attached?

    rails_blob_url(avatar, host: backend_host)
  end

  def as_json(options = {})
    super(options.merge(except: %w[credentials]))
  end
end
