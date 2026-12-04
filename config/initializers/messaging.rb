Rails.application.config.x.messaging.tap do |cfg|
  cfg.connect_timeout  = 5
  cfg.read_timeout     = 10
  cfg.max_body_length  = 4096
end

# to_prepare, not after_initialize: Registry and Publish live in app/ (reloadable).
# A dev code reload replaces them with empty modules; to_prepare re-registers
# after every reload (and runs once at boot in production).
Rails.application.config.to_prepare do
  Messaging::Registry.register(
    :meta_whatsapp,
    Messaging::Providers::MetaWhatsapp::Adapter
  )

  Messaging::Registry.register(
    :three_sixty_dialog,
    Messaging::Providers::ThreeSixtyDialog::Adapter
  )

  Messaging::Registry.register(
    :meta_messenger,
    Messaging::Providers::MetaMessenger::Adapter
  )

  Messaging::Registry.register(
    :meta_instagram,
    Messaging::Providers::MetaInstagram::Adapter
  )

  Messaging::Registry.register(
    :telegram_bot,
    Messaging::Providers::Telegram::Adapter
  )

  # WA-005: fan out messaging events to customer webhooks
  Messaging::Events::Publish.subscribe do |name, message|
    Webhooks::Dispatcher.call(name, message)
  end
end
