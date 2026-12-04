class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("SMTP_FROM", "no-reply@whatsappmessanger.com")
  layout "mailer"
end
