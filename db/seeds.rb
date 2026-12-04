# Demo seed data — fake data only, safe for any environment.
# Idempotent: find_or_create_by! on natural keys so re-runs are safe.
# Only seeds models with existing model files.

require "digest"

puts "Seeding demo data..."

# ─── Demo User ───────────────────────────────────────────────────────────────

demo_user = User.find_or_initialize_by(email: "demo@example.com")
if demo_user.new_record?
  demo_user.assign_attributes(
    first_name:         "Demo",
    last_name:          "User",
    phone:              "+14155550100",
    provider:           "email",
    uid:                "demo@example.com",
    smtp_check_enabled: true
  )
end
demo_user.password = "Demo1234!"
demo_user.confirmed_at ||= Time.current
demo_user.save!

# Second team member so membership / org has depth
team_member = User.find_or_initialize_by(email: "alice.ops@example.com")
if team_member.new_record?
  team_member.assign_attributes(
    first_name: "Alice",
    last_name:  "Ops",
    phone:      "+14155550199",
    provider:   "email",
    uid:        "alice.ops@example.com"
  )
end
team_member.password = "Demo1234!"
team_member.confirmed_at ||= Time.current
team_member.save!

puts "  ✓ Users (demo@example.com / Demo1234!)"

# ─── Organization & Memberships ──────────────────────────────────────────────

# Use the user's primary (first) org so the app's current_organization resolves
# to the same org that holds all seed data.
primary_membership = demo_user.memberships.includes(:organization).order(created_at: :asc).first
org = if primary_membership
  primary_membership.organization
else
  o = Organization.create!(name: "Acme Corp Demo")
  Membership.create!(organization: o, user: demo_user, role: "admin")
  o
end

Membership.find_or_create_by!(organization: org, user: team_member) { |m| m.role = "member" }

puts "  ✓ Organization + 2 memberships"

# ─── Messaging Accounts ───────────────────────────────────────────────────────

main_account = MessagingAccount.find_or_initialize_by(
  user: demo_user, provider: "meta_whatsapp", phone_number: "+14155550100"
)
main_account.assign_attributes(
  organization:         org,
  channel:              "whatsapp",
  name:                 "Acme Support (WhatsApp)",
  display_name:         "Acme Support",
  external_number_id:   "112233445566778",
  external_account_id:  "998877665544332",
  external_app_id:      "demo_app_001",
  credentials:          '{"access_token":"demo_encrypted_token_main"}',
  status:               "connected",
  webhook_status:       "verified",
  token_expires_at:     1.year.from_now,
  connection_checked_at: Time.current,
  settings:             { "greeting" => "Hi! How can we help you today?" }
)
main_account.save!

# Second account: a sandbox / staging channel
sandbox_account = MessagingAccount.find_or_initialize_by(
  user: demo_user, provider: "three_sixty_dialog", phone_number: "+14155550101"
)
sandbox_account.assign_attributes(
  organization:         org,
  channel:              "whatsapp",
  name:                 "Acme Sandbox (360dialog)",
  display_name:         "Acme Sandbox",
  external_number_id:   "222333444555666",
  external_account_id:  "999888777666555",
  external_app_id:      "demo_app_002",
  credentials:          '{"api_key":"demo_encrypted_key_sandbox"}',
  status:               "connected",
  webhook_status:       "verified",
  token_expires_at:     6.months.from_now,
  connection_checked_at: 2.days.ago,
  settings:             {}
)
sandbox_account.save!

# Third account: pending / not yet connected
pending_account = MessagingAccount.find_or_initialize_by(
  user: demo_user, provider: "meta_whatsapp", phone_number: "+14155550102"
)
if pending_account.new_record?
  pending_account.assign_attributes(
    organization:    org,
    channel:         "whatsapp",
    name:            "New UK Number",
    display_name:    nil,
    status:          "pending",
    webhook_status:  "unverified",
    settings:        {}
  )
  pending_account.save!
else
  pending_account.update!(organization: org)
end

puts "  ✓ 3 messaging accounts (active, sandbox, pending)"

# ─── Message Templates ────────────────────────────────────────────────────────

templates = [
  {
    name: "welcome_message", language: "en_US", category: "UTILITY", waba_status: "APPROVED",
    components: [
      { "type" => "HEADER", "format" => "TEXT", "text" => "Welcome to Acme Corp!" },
      { "type" => "BODY",   "text"   => 'Hi {{1}}, thanks for reaching out. We will get back to you shortly.' },
      { "type" => "FOOTER", "text"   => "Acme Corp Support" }
    ]
  },
  {
    name: "order_shipped", language: "en_US", category: "UTILITY", waba_status: "APPROVED",
    components: [
      { "type" => "HEADER", "format" => "TEXT", "text" => "Your Order Has Shipped" },
      { "type" => "BODY",   "text"   => 'Hi {{1}}, your order #{{2}} has been shipped and is on its way!' },
      { "type" => "FOOTER", "text"   => "Acme Corp" },
      { "type" => "BUTTONS", "buttons" => [{ "type" => "URL", "text" => "Track Order", "url" => "https://track.acmecorp.example/order" }] }
    ]
  },
  {
    name: "appointment_reminder", language: "en_US", category: "UTILITY", waba_status: "APPROVED",
    components: [
      { "type" => "BODY", "text" => 'Reminder: You have an appointment on {{1}} at {{2}}. Reply YES to confirm or NO to cancel.' }
    ]
  },
  {
    name: "invoice_ready", language: "en_US", category: "UTILITY", waba_status: "APPROVED",
    components: [
      { "type" => "HEADER", "format" => "DOCUMENT" },
      { "type" => "BODY",   "text"   => 'Hi {{1}}, your invoice {{2}} for {{3}} is ready for review.' },
      { "type" => "FOOTER", "text"   => "Acme Billing" }
    ]
  },
  {
    name: "feedback_request", language: "en_US", category: "MARKETING", waba_status: "APPROVED",
    components: [
      { "type" => "BODY", "text" => 'Hi {{1}}, how was your experience with us? Reply with 1 (poor) to 5 (excellent).' },
      { "type" => "BUTTONS", "buttons" => [
        { "type" => "QUICK_REPLY", "text" => "1 - Poor" },
        { "type" => "QUICK_REPLY", "text" => "3 - Okay" },
        { "type" => "QUICK_REPLY", "text" => "5 - Excellent" }
      ]}
    ]
  },
  {
    name: "promo_summer_sale", language: "en_US", category: "MARKETING", waba_status: "PENDING",
    components: [
      { "type" => "HEADER", "format" => "IMAGE" },
      { "type" => "BODY",   "text"   => 'Summer Sale! Get {{1}}% off on all services this week. Use code SUMMER{{2}}.' },
      { "type" => "FOOTER", "text"   => "Reply STOP to unsubscribe" }
    ]
  },
  {
    name: "payment_failed", language: "en_US", category: "UTILITY", waba_status: "APPROVED",
    components: [
      { "type" => "BODY", "text" => 'Hi {{1}}, your payment of {{2}} on {{3}} was unsuccessful. Please update your payment method.' },
      { "type" => "BUTTONS", "buttons" => [{ "type" => "URL", "text" => "Update Payment", "url" => "https://billing.acmecorp.example/update" }] }
    ]
  },
  {
    name: "account_verified", language: "en_US", category: "UTILITY", waba_status: "REJECTED",
    components: [
      { "type" => "BODY", "text" => 'Your account has been verified. You can now access all features.' }
    ]
  },
]

templates.each do |t|
  MessageTemplate.find_or_create_by!(
    messaging_account: main_account, name: t[:name], language: t[:language]
  ) do |tmpl|
    tmpl.category    = t[:category]
    tmpl.waba_status = t[:waba_status]
    tmpl.components  = t[:components]
  end
end

puts "  ✓ #{templates.size} message templates"

# ─── Conversations & Messages ─────────────────────────────────────────────────

conversation_threads = [
  {
    phone: "+447700900001", name: "Liam Thompson",   status: "open",     unread: 3,
    last_ago: 2.hours,  inbound_ago: 1.9.hours,
    messages: [
      { dir: "inbound",  type: "text",  body: "Hi! I need help with my recent order.",              ago: 3.hours,     status: "read" },
      { dir: "outbound", type: "text",  body: "Hello Liam! Of course, what's your order number?",   ago: 2.9.hours,   status: "delivered" },
      { dir: "inbound",  type: "text",  body: "It's #AC-20045. The package hasn't arrived yet.",    ago: 2.5.hours,   status: "read" },
      { dir: "outbound", type: "text",  body: "I'm checking that now for you, one moment please.",  ago: 2.3.hours,   status: "delivered" },
      { dir: "inbound",  type: "text",  body: "Thanks! I appreciate it.",                           ago: 2.1.hours,   status: "read" },
      { dir: "inbound",  type: "image", body: nil,                                                  ago: 1.9.hours,   status: "read",
        media: { mime: "image/jpeg", size: 245_123, filename: "order_screenshot.jpg", caption: "My order confirmation", provider_id: "media_img_001" } },
    ]
  },
  {
    phone: "+447700900002", name: "Sophie Evans",    status: "open",     unread: 1,
    last_ago: 4.hours,  inbound_ago: 4.hours,
    messages: [
      { dir: "outbound", type: "template", body: "Hi Sophie, your invoice INV-0004 for $3,900 is ready for review.", ago: 5.hours,   status: "read" },
      { dir: "inbound",  type: "text",     body: "Got it, I'll review and pay today.",              ago: 4.5.hours,  status: "read" },
      { dir: "inbound",  type: "text",     body: "Actually, can you also send a PDF copy?",         ago: 4.hours,    status: "delivered" },
    ]
  },
  {
    phone: "+447700900003", name: "Noah Williams",   status: "open",     unread: 0,
    last_ago: 1.day,    inbound_ago: 1.8.days,
    messages: [
      { dir: "inbound",  type: "text", body: "What are your business hours?",                       ago: 2.days,     status: "read" },
      { dir: "outbound", type: "text", body: "We're available Monday to Friday, 9am–6pm GMT.",      ago: 1.9.days,   status: "read" },
      { dir: "inbound",  type: "text", body: "Perfect, thanks!",                                    ago: 1.8.days,   status: "read" },
      { dir: "outbound", type: "text", body: "Happy to help! Let us know if you need anything.",    ago: 1.day,      status: "delivered" },
    ]
  },
  {
    phone: "+447700900004", name: "Olivia Brown",    status: "archived", unread: 0,
    last_ago: 2.days,   inbound_ago: 2.8.days,
    messages: [
      { dir: "inbound",  type: "text", body: "I'd like to cancel my subscription.",                 ago: 3.days,     status: "read" },
      { dir: "outbound", type: "text", body: "I'm sorry to hear that. May I ask why?",              ago: 2.9.days,   status: "read" },
      { dir: "inbound",  type: "text", body: "It's too expensive for now, maybe I'll return later.",ago: 2.8.days,   status: "read" },
      { dir: "outbound", type: "text", body: "Understood! Your subscription has been cancelled. You're welcome back anytime.", ago: 2.days, status: "delivered" },
    ]
  },
  {
    phone: "+447700900005", name: "James Jones",     status: "archived", unread: 0,
    last_ago: 3.days,   inbound_ago: 3.days,
    messages: [
      { dir: "inbound",  type: "text", body: "My invoice shows the wrong billing address.",         ago: 4.days,     status: "read" },
      { dir: "outbound", type: "text", body: "My apologies! Let me correct that right away.",       ago: 3.9.days,   status: "read" },
      { dir: "outbound", type: "text", body: "Done! The updated invoice has been sent to your email.", ago: 3.8.days, status: "read" },
      { dir: "inbound",  type: "text", body: "Perfect, thank you so much.",                         ago: 3.days,     status: "read" },
    ]
  },
  {
    phone: "+447700900006", name: "Amelia Davis",    status: "open",     unread: 5,
    last_ago: 25.minutes, inbound_ago: 25.minutes,
    messages: [
      { dir: "inbound",  type: "text",  body: "URGENT: Our integration is down!!",                 ago: 1.hour,       status: "read" },
      { dir: "inbound",  type: "text",  body: "We're getting 500 errors on every API call.",       ago: 55.minutes,   status: "read" },
      { dir: "inbound",  type: "text",  body: "Hello? Anyone there?",                              ago: 45.minutes,   status: "read" },
      { dir: "inbound",  type: "text",  body: "This is costing us real money, please help!",       ago: 35.minutes,   status: "delivered" },
      { dir: "inbound",  type: "audio", body: nil,                                                 ago: 25.minutes,   status: "delivered",
        media: { mime: "audio/ogg; codecs=opus", size: 48_200, filename: "voice_note_amelia.ogg", caption: nil, provider_id: "media_audio_001" } },
    ]
  },
  {
    phone: "+447700900007", name: "Lucas Wilson",    status: "open",     unread: 2,
    last_ago: 1.hour,   inbound_ago: 50.minutes,
    messages: [
      { dir: "inbound",  type: "text", body: "Hey, do you support multi-currency invoices?",        ago: 2.hours,    status: "read" },
      { dir: "outbound", type: "text", body: "Yes! We support USD, EUR, GBP, AUD, and more.",       ago: 1.9.hours,  status: "read" },
      { dir: "inbound",  type: "text", body: "Great! What about crypto payments?",                  ago: 1.hour,     status: "delivered" },
      { dir: "inbound",  type: "text", body: "Or do you have a Stripe integration?",               ago: 50.minutes, status: "delivered" },
    ]
  },
  {
    phone: "+447700900008", name: "Isabella Taylor", status: "open",     unread: 0,
    last_ago: 6.hours,  inbound_ago: 6.hours,
    messages: [
      { dir: "inbound",  type: "text", body: "Hi, I want to verify a list of email addresses.",     ago: 7.hours,    status: "read" },
      { dir: "outbound", type: "text", body: "Of course! You can upload a CSV file from your dashboard under Email Verification.", ago: 6.5.hours, status: "read" },
      { dir: "inbound",  type: "document", body: nil,                                               ago: 6.hours,    status: "delivered",
        media: { mime: "text/csv", size: 12_400, filename: "email_list_march.csv", caption: "My email list", provider_id: "media_doc_001" } },
    ]
  },
  {
    phone: "+447700900009", name: "Ethan Moore",     status: "open",     unread: 0,
    last_ago: 5.hours,  inbound_ago: 5.hours,
    messages: [
      { dir: "outbound", type: "text", body: "Hi Ethan, just following up on invoice INV-0007. It's now 60 days overdue.", ago: 6.hours,  status: "read" },
      { dir: "inbound",  type: "text", body: "Sorry about that! I'll process the payment today.",   ago: 5.5.hours,  status: "read" },
      { dir: "outbound", type: "text", body: "Thank you! Let us know if you need any assistance.",  ago: 5.hours,    status: "delivered" },
    ]
  },
  {
    phone: "+447700900010", name: "Mia Anderson",    status: "archived", unread: 0,
    last_ago: 7.days,   inbound_ago: 7.days,
    messages: [
      { dir: "inbound",  type: "text", body: "Do you offer annual billing discounts?",              ago: 8.days,     status: "read" },
      { dir: "outbound", type: "text", body: "Yes! Annual plans receive 20% off compared to monthly rates.", ago: 7.9.days, status: "read" },
      { dir: "inbound",  type: "text", body: "I'll discuss it with my team and get back to you.",  ago: 7.5.days,   status: "read" },
      { dir: "outbound", type: "text", body: "Take your time! Feel free to reach out anytime.",    ago: 7.days,     status: "read" },
    ]
  },
  {
    phone: "+447700900011", name: "Chris Patel",     status: "open",     unread: 0,
    last_ago: 3.hours,  inbound_ago: 4.hours,
    messages: [
      { dir: "inbound",  type: "text",  body: "Can I get a refund for the duplicate charge?",      ago: 5.hours,    status: "read" },
      { dir: "outbound", type: "text",  body: "I see the duplicate charge. Let me raise this with our billing team.", ago: 4.5.hours, status: "read" },
      { dir: "inbound",  type: "text",  body: "Thanks. How long will it take?",                    ago: 4.hours,    status: "read" },
      { dir: "outbound", type: "text",  body: "Typically 3–5 business days. I've escalated it now.", ago: 3.hours,  status: "delivered" },
    ]
  },
  {
    phone: "+447700900012", name: "Zara Hussein",    status: "open",     unread: 1,
    last_ago: 15.minutes, inbound_ago: 15.minutes,
    messages: [
      { dir: "outbound", type: "template", body: 'Hi Zara, your appointment is on Monday 2 Dec at 10:00am. Reply YES to confirm.', ago: 1.day, status: "read" },
      { dir: "inbound",  type: "text",     body: "YES",                                            ago: 15.minutes, status: "delivered" },
    ]
  },
]

conversation_threads.each do |ct|
  convo = Conversation.find_or_create_by!(
    messaging_account: main_account,
    contact_phone_number: ct[:phone]
  ) do |cv|
    cv.contact_name    = ct[:name]
    cv.status          = ct[:status]
    cv.unread_count    = ct[:unread]
    cv.last_message_at = ct[:last_ago].ago
    cv.last_inbound_at = ct[:inbound_ago].ago
    cv.metadata        = { "source" => "demo_seed" }
  end

  ct[:messages].each_with_index do |msg, idx|
    ext_id = "demo_#{ct[:phone].gsub('+', '')}_#{idx}"
    next if Message.exists?(provider: "meta_whatsapp", external_id: ext_id)

    created_msg = Message.create!(
      conversation:      convo,
      messaging_account: main_account,
      provider:          "meta_whatsapp",
      external_id:       ext_id,
      direction:         msg[:dir],
      message_type:      msg[:type],
      status:            msg[:status],
      from_phone_number: msg[:dir] == "inbound" ? ct[:phone] : "+14155550100",
      to_phone_number:   msg[:dir] == "inbound" ? "+14155550100" : ct[:phone],
      body:              msg[:body],
      payload:           { "demo" => true },
      sent_at:           msg[:ago].ago,
      delivered_at:      (msg[:ago] - 10.seconds).ago,
      read_at:           msg[:status] == "read" ? (msg[:ago] - 5.seconds).ago : nil,
      created_at:        msg[:ago].ago,
      updated_at:        msg[:ago].ago
    )

    if (m = msg[:media])
      MessageMedium.find_or_create_by!(message: created_msg) do |mm|
        mm.mime_type         = m[:mime]
        mm.file_size         = m[:size]
        mm.filename          = m[:filename]
        mm.caption           = m[:caption]
        mm.url               = "https://cdn.example.com/demo/#{m[:filename]}"
        mm.provider_media_id = m[:provider_id]
      end
    end
  end
end

puts "  ✓ #{conversation_threads.size} conversations with messages & media"

# ─── Provider Webhook Events (inbound raw payloads) ───────────────────────────

provider_events = [
  { status: "processed", ago: 2.hours,  payload: { "object" => "whatsapp_business_account", "entry" => [{ "id" => "123", "changes" => [{ "value" => { "messaging_product" => "whatsapp", "metadata" => { "phone_number_id" => "112233445566778" }, "messages" => [{ "from" => "+447700900001", "type" => "text", "text" => { "body" => "Hi! I need help with my recent order." } }] }, "field" => "messages" }] }] } },
  { status: "processed", ago: 4.hours,  payload: { "object" => "whatsapp_business_account", "entry" => [{ "id" => "123", "changes" => [{ "value" => { "messaging_product" => "whatsapp", "statuses" => [{ "id" => "demo_14155550100_0", "status" => "delivered", "recipient_id" => "+447700900002" }] }, "field" => "messages" }] }] } },
  { status: "processed", ago: 6.hours,  payload: { "object" => "whatsapp_business_account", "entry" => [{ "id" => "123", "changes" => [{ "value" => { "messaging_product" => "whatsapp", "statuses" => [{ "id" => "demo_14155550100_1", "status" => "read", "recipient_id" => "+447700900003" }] }, "field" => "messages" }] }] } },
  { status: "failed",    ago: 12.hours, payload: { "object" => "whatsapp_business_account", "entry" => [{ "id" => "456", "changes" => [{ "value" => { "messaging_product" => "whatsapp", "errors" => [{ "code" => 130429, "title" => "Rate limit hit" }] }, "field" => "messages" }] }] }, error: "Rate limit hit: 130429" },
  { status: "pending",   ago: 5.minutes, payload: { "object" => "whatsapp_business_account", "entry" => [{ "id" => "123", "changes" => [{ "value" => { "messaging_product" => "whatsapp", "messages" => [{ "from" => "+447700900006", "type" => "audio" }] }, "field" => "messages" }] }] } },
]

provider_events.each_with_index do |pe, idx|
  next if ProviderWebhookEvent.exists?(
    provider: "meta_whatsapp",
    received_at: (pe[:ago] - 1.second).ago..(pe[:ago] + 1.second).ago
  )
  ProviderWebhookEvent.create!(
    provider:            "meta_whatsapp",
    signature:           "sha256=demo_sig_#{idx}",
    payload:             pe[:payload],
    status:              pe[:status],
    messaging_account:   pe[:status] == "failed" ? nil : main_account,
    error_message:       pe[:error],
    received_at:         pe[:ago].ago,
    processed_at:        pe[:status] == "processed" ? (pe[:ago] - 1.second).ago : nil,
    created_at:          pe[:ago].ago,
    updated_at:          pe[:ago].ago
  )
end

puts "  ✓ #{provider_events.size} provider webhook events"

# ─── API Applications, Tokens & Webhooks ─────────────────────────────────────

app = ApiApplication.find_or_initialize_by(user: demo_user, name: "Acme Main App")
app.assign_attributes(organization: org, description: "Primary integration app for CRM and billing systems.", status: "active")
app.save!

sandbox_app = ApiApplication.find_or_initialize_by(user: demo_user, name: "Acme Sandbox App")
sandbox_app.assign_attributes(organization: org, description: "Sandbox app for testing integrations.", status: "active")
sandbox_app.save!

unless app.api_tokens.exists?
  token_raw = SecureRandom.hex(24)
  ApiToken.create!(
    api_application: app,
    name:            "Production Token",
    token_digest:    Digest::SHA256.hexdigest(token_raw),
    token_prefix:    "prod_",
    scopes:          ["messages:read", "messages:write", "webhooks:manage"],
    expires_at:      1.year.from_now,
    last_used_at:    1.hour.ago
  )

  token_raw2 = SecureRandom.hex(24)
  ApiToken.create!(
    api_application: app,
    name:            "Read-Only Token",
    token_digest:    Digest::SHA256.hexdigest(token_raw2),
    token_prefix:    "ro_",
    scopes:          ["messages:read"],
    expires_at:      6.months.from_now,
    last_used_at:    3.days.ago
  )
end

unless sandbox_app.api_tokens.exists?
  token_raw = SecureRandom.hex(24)
  ApiToken.create!(
    api_application: sandbox_app,
    name:            "Sandbox Token",
    token_digest:    Digest::SHA256.hexdigest(token_raw),
    token_prefix:    "sbx_",
    scopes:          ["messages:read", "messages:write"],
    expires_at:      3.months.from_now,
    last_used_at:    2.days.ago
  )
end

puts "  ✓ 2 API applications with tokens"

unless app.api_webhooks.exists?
  webhook_crm = ApiWebhook.create!(
    api_application:      app,
    url:                  "https://crm.example.com/hooks/whatsapp",
    secret:               SecureRandom.hex(16),
    events:               ["message.received", "message.delivered", "message.read", "message.failed"],
    status:               "active",
    description:          "CRM integration webhook",
    last_delivery_at:     2.hours.ago,
    last_success_at:      2.hours.ago,
    last_failure_at:      nil,
    consecutive_failures: 0
  )

  webhook_billing = ApiWebhook.create!(
    api_application:      app,
    url:                  "https://billing.example.com/webhooks/notifications",
    secret:               SecureRandom.hex(16),
    events:               ["message.received"],
    status:               "active",
    description:          "Billing system notification webhook",
    last_delivery_at:     1.day.ago,
    last_success_at:      1.day.ago,
    last_failure_at:      nil,
    consecutive_failures: 0
  )

  webhook_failing = ApiWebhook.create!(
    api_application:      app,
    url:                  "https://legacy.example.com/old-webhook",
    secret:               SecureRandom.hex(16),
    events:               ["message.received", "message.delivered"],
    status:               "disabled",
    description:          "Legacy endpoint (retired)",
    last_delivery_at:     5.days.ago,
    last_success_at:      10.days.ago,
    last_failure_at:      5.days.ago,
    consecutive_failures: 7
  )

  # Webhook events + deliveries for the active CRM webhook
  event_types = ["message.received", "message.delivered", "message.read"]
  event_types.each_with_index do |etype, i|
    evt = WebhookEvent.create!(
      api_application: app,
      event_type:      etype,
      resource_type:   "Message",
      resource_id:     nil,
      payload:         { "event" => etype, "demo" => true, "index" => i, "timestamp" => (i.hours + 2.hours).ago.iso8601 }
    )

    ApiWebhookDelivery.create!(
      webhook_event:   evt,
      api_webhook:     webhook_crm,
      status:          "delivered",
      attempts:        1,
      response_status: 200,
      response_body:   '{"ok":true}',
      last_attempt_at: (i.hours + 2.hours).ago,
      delivered_at:    (i.hours + 2.hours).ago
    )
  end

  # A failed delivery for the legacy webhook
  failed_evt = WebhookEvent.create!(
    api_application: app,
    event_type:      "message.received",
    resource_type:   "Message",
    resource_id:     nil,
    payload:         { "event" => "message.received", "demo" => true }
  )

  ApiWebhookDelivery.create!(
    webhook_event:   failed_evt,
    api_webhook:     webhook_failing,
    status:          "failed",
    attempts:        5,
    response_status: 502,
    response_body:   "Bad Gateway",
    error_message:   "Max retries exceeded. Last response: 502 Bad Gateway.",
    last_attempt_at: 5.days.ago,
    failed_at:       5.days.ago
  )
end

puts "  ✓ 3 webhooks with events and deliveries"

# ─── Done ─────────────────────────────────────────────────────────────────────

# ─── Contacts ─────────────────────────────────────────────────────────────────

contacts_data = [
  { phone: "+447700900001", name: "Liam Thompson",   email: "liam.thompson@example.com",  tags: ["customer", "enterprise"],  notes: "Key enterprise account, handles procurement.",        opted_in: true,  custom_fields: { "account_tier" => "enterprise", "region" => "UK" } },
  { phone: "+447700900002", name: "Sophie Evans",    email: "sophie.evans@example.com",   tags: ["customer", "billing"],     notes: "Had billing dispute in Q3, resolved.",                opted_in: true,  custom_fields: { "account_tier" => "pro", "region" => "UK" } },
  { phone: "+447700900003", name: "Noah Williams",   email: "noah.w@example.com",         tags: ["prospect"],                notes: nil,                                                   opted_in: true,  custom_fields: {} },
  { phone: "+447700900004", name: "Olivia Brown",    email: "olivia.brown@example.com",   tags: ["churned"],                 notes: "Cancelled due to price. Potential win-back in Q2.",   opted_in: false, custom_fields: { "cancellation_reason" => "price" },             opted_out_at: 2.days.ago },
  { phone: "+447700900005", name: "James Jones",     email: "james.jones@example.com",    tags: ["customer"],                notes: nil,                                                   opted_in: true,  custom_fields: {} },
  { phone: "+447700900006", name: "Amelia Davis",    email: "amelia.davis@example.com",   tags: ["customer", "enterprise", "urgent"], notes: "Integration team contact. Very responsive.",  opted_in: true,  custom_fields: { "account_tier" => "enterprise", "csm" => "alice" } },
  { phone: "+447700900007", name: "Lucas Wilson",    email: "lucas.wilson@example.com",   tags: ["prospect"],                notes: "Interested in multi-currency + payment integrations.", opted_in: true,  custom_fields: { "deal_stage" => "evaluation" } },
  { phone: "+447700900008", name: "Isabella Taylor", email: "isabella.t@example.com",     tags: ["customer"],                notes: nil,                                                   opted_in: true,  custom_fields: {} },
  { phone: "+447700900009", name: "Ethan Moore",     email: "ethan.moore@example.com",    tags: ["customer", "overdue"],     notes: "Invoice 60 days overdue, escalate if no payment.",    opted_in: true,  custom_fields: { "outstanding_amount" => "1200.00" } },
  { phone: "+447700900010", name: "Mia Anderson",    email: "mia.anderson@example.com",   tags: ["prospect"],                notes: "Evaluating annual plan.",                             opted_in: true,  custom_fields: { "deal_stage" => "negotiation" } },
  { phone: "+447700900011", name: "Chris Patel",     email: "chris.patel@example.com",    tags: ["customer", "billing"],     notes: "Duplicate charge raised. Refund in progress.",        opted_in: true,  custom_fields: {} },
  { phone: "+447700900012", name: "Zara Hussein",    email: "zara.hussein@example.com",   tags: ["customer"],                notes: "Appointment booked for 2 Dec.",                       opted_in: true,  custom_fields: { "appointment_date" => "2026-12-02" } },
]

contacts = contacts_data.each_with_object({}) do |cd, h|
  c = Contact.find_or_initialize_by(organization: org, phone_number: cd[:phone])
  attrs = { name: cd[:name], email: cd[:email], tags: cd[:tags], notes: cd[:notes],
            opted_in: cd[:opted_in], custom_fields: cd[:custom_fields] }
  attrs[:opted_out_at] = cd[:opted_out_at] if cd[:opted_out_at]
  c.assign_attributes(attrs)
  c.save!
  h[cd[:phone]] = c
end

puts "  ✓ #{contacts.size} contacts"

# ─── Labels ───────────────────────────────────────────────────────────────────

labels_data = [
  { name: "urgent",        color: "#EF4444", description: "Needs immediate attention" },
  { name: "billing",       color: "#F59E0B", description: "Billing and payment related" },
  { name: "technical",     color: "#3B82F6", description: "Technical issues and integrations" },
  { name: "sales",         color: "#10B981", description: "Sales and upsell opportunities" },
  { name: "follow-up",     color: "#8B5CF6", description: "Scheduled follow-up needed" },
  { name: "vip",           color: "#EC4899", description: "High-value or VIP customer" },
]

labels = labels_data.each_with_object({}) do |ld, h|
  l = Label.find_or_create_by!(organization: org, name: ld[:name]) do |lb|
    lb.color       = ld[:color]
    lb.description = ld[:description]
  end
  h[ld[:name]] = l
end

puts "  ✓ #{labels.size} labels"

# Apply labels to some conversations
label_assignments = {
  "+447700900006" => ["urgent", "technical", "vip"],
  "+447700900001" => ["follow-up"],
  "+447700900002" => ["billing"],
  "+447700900009" => ["billing", "follow-up"],
  "+447700900011" => ["billing"],
  "+447700900007" => ["sales"],
  "+447700900012" => ["follow-up"],
}

label_assignments.each do |phone, label_names|
  convo = Conversation.find_by(messaging_account: main_account, contact_phone_number: phone)
  next unless convo

  label_names.each do |lname|
    lbl = labels[lname]
    next unless lbl
    Labeling.find_or_create_by!(label: lbl, labelable: convo)
  end
end

puts "  ✓ Label assignments applied"

# ─── CRM fields on Conversations ──────────────────────────────────────────────

crm_updates = {
  "+447700900001" => { contact: contacts["+447700900001"], assigned_user: demo_user,   priority: "normal" },
  "+447700900002" => { contact: contacts["+447700900002"], assigned_user: team_member, priority: "normal" },
  "+447700900003" => { contact: contacts["+447700900003"], assigned_user: demo_user,   priority: "normal" },
  "+447700900004" => { contact: contacts["+447700900004"], assigned_user: nil,         priority: "normal", resolved_at: 2.days.ago },
  "+447700900005" => { contact: contacts["+447700900005"], assigned_user: team_member, priority: "normal", resolved_at: 3.days.ago },
  "+447700900006" => { contact: contacts["+447700900006"], assigned_user: demo_user,   priority: "urgent" },
  "+447700900007" => { contact: contacts["+447700900007"], assigned_user: demo_user,   priority: "normal" },
  "+447700900008" => { contact: contacts["+447700900008"], assigned_user: team_member, priority: "normal" },
  "+447700900009" => { contact: contacts["+447700900009"], assigned_user: demo_user,   priority: "high" },
  "+447700900010" => { contact: contacts["+447700900010"], assigned_user: nil,         priority: "normal", resolved_at: 7.days.ago },
  "+447700900011" => { contact: contacts["+447700900011"], assigned_user: team_member, priority: "high" },
  "+447700900012" => { contact: contacts["+447700900012"], assigned_user: demo_user,   priority: "normal" },
}

crm_updates.each do |phone, attrs|
  convo = Conversation.find_by(messaging_account: main_account, contact_phone_number: phone)
  next unless convo
  convo.update!(
    contact:       attrs[:contact],
    assigned_user: attrs[:assigned_user],
    priority:      attrs[:priority],
    resolved_at:   attrs[:resolved_at]
  )
end

puts "  ✓ CRM fields set on conversations"

# ─── Internal Notes ───────────────────────────────────────────────────────────

internal_notes_data = [
  { phone: "+447700900001", user: demo_user,   body: "Checked with logistics — parcel #AC-20045 is stuck at the sorting depot. ETA updated to Monday. Following up with courier." },
  { phone: "+447700900001", user: team_member, body: "Courier confirmed the delay is due to a bank holiday. Customer has been patient, offer a 10% discount voucher on next order." },
  { phone: "+447700900006", user: demo_user,   body: "Their integration was using a deprecated API endpoint. Sent them the migration guide. Asked them to retry and confirm." },
  { phone: "+447700900006", user: team_member, body: "URGENT: Escalated to engineering. The rate-limit on their account was incorrectly applied. Fix deployed at 14:30 UTC." },
  { phone: "+447700900009", user: demo_user,   body: "Sent follow-up for INV-0007. Customer promised payment today. Set a reminder for tomorrow if no confirmation received." },
  { phone: "+447700900011", user: team_member, body: "Duplicate charge confirmed in Stripe dashboard. Refund of £49.00 initiated. Transaction ID: ch_3Qx_demo_refund." },
  { phone: "+447700900002", user: demo_user,   body: "PDF copy of INV-0004 sent via email. Customer confirmed receipt at 11:40." },
]

internal_notes_data.each do |nd|
  convo = Conversation.find_by(messaging_account: main_account, contact_phone_number: nd[:phone])
  next unless convo
  next if InternalNote.exists?(conversation: convo, body: nd[:body])
  InternalNote.create!(conversation: convo, user: nd[:user], body: nd[:body])
end

puts "  ✓ #{internal_notes_data.size} internal notes"

# ─── Canned Responses ─────────────────────────────────────────────────────────

canned_responses_data = [
  { shortcut: "greet",        name: "Greeting",                    body: "Hi {{name}}! 👋 Thanks for reaching out to Acme Support. How can I help you today?" },
  { shortcut: "hours",        name: "Business Hours",              body: "Our support team is available Monday to Friday, 9am–6pm GMT. We'll get back to you as soon as possible!" },
  { shortcut: "escalate",     name: "Escalation Notice",           body: "I'm escalating this to our specialist team right now. You'll hear back within 2 business hours." },
  { shortcut: "refund",       name: "Refund Initiated",            body: "I've initiated a refund of {{amount}} to your original payment method. It typically takes 3–5 business days to appear." },
  { shortcut: "inv-send",     name: "Invoice Sent",                body: "I've resent invoice {{invoice_number}} to {{email}}. Please check your spam folder if you don't see it within a few minutes." },
  { shortcut: "ty",           name: "Thank You",                   body: "Thanks so much for your patience! Is there anything else I can help you with today?" },
  { shortcut: "close",        name: "Closing Message",             body: "Great, I'm glad we could sort that out! We'll close this ticket now. Feel free to reach out anytime — we're always here to help. 😊" },
  { shortcut: "appt-confirm", name: "Appointment Confirmation",    body: "Your appointment on {{date}} at {{time}} is confirmed ✅. We look forward to seeing you!" },
  { shortcut: "api-docs",     name: "API Documentation Link",      body: "You can find our full API documentation at https://docs.acmecorp.example/api. Let me know if you have any questions!" },
  { shortcut: "snooze",       name: "Following Up Soon",           body: "No worries! I'll follow up with you on {{date}}. Have a great day!" },
]

canned_responses_data.each do |cr|
  CannedResponse.find_or_create_by!(organization: org, shortcut: cr[:shortcut]) do |r|
    r.name = cr[:name]
    r.body = cr[:body]
  end
end

puts "  ✓ #{canned_responses_data.size} canned responses"

# ─── Routing Rules ────────────────────────────────────────────────────────────

routing_rules_data = [
  {
    name: "Assign urgent messages to Demo User", priority: 10, active: true,
    conditions: [{ "field" => "message_body", "operator" => "contains", "value" => "URGENT" }],
    action: { "type" => "assign_user", "user_id" => demo_user.id }
  },
  {
    name: "Label billing keywords", priority: 20, active: true,
    conditions: [{ "field" => "message_body", "operator" => "contains_any", "value" => ["invoice", "payment", "refund", "charge", "billing"] }],
    action: { "type" => "add_label", "label" => "billing" }
  },
  {
    name: "Label technical issues", priority: 30, active: true,
    conditions: [{ "field" => "message_body", "operator" => "contains_any", "value" => ["API", "integration", "error", "500", "bug"] }],
    action: { "type" => "add_label", "label" => "technical" }
  },
  {
    name: "Auto-assign sandbox account to Alice", priority: 40, active: true,
    conditions: [{ "field" => "messaging_account_id", "operator" => "equals", "value" => sandbox_account.id }],
    action: { "type" => "assign_user", "user_id" => team_member.id }
  },
  {
    name: "Flag VIP contacts", priority: 50, active: true,
    conditions: [{ "field" => "contact_tag", "operator" => "includes", "value" => "enterprise" }],
    action: { "type" => "add_label", "label" => "vip" }
  },
  {
    name: "Auto-close opted-out contacts (legacy)", priority: 100, active: false,
    conditions: [{ "field" => "contact_opted_in", "operator" => "equals", "value" => false }],
    action: { "type" => "set_status", "status" => "archived" }
  },
]

routing_rules_data.each do |rr|
  RoutingRule.find_or_create_by!(organization: org, name: rr[:name]) do |r|
    r.conditions = rr[:conditions]
    r.action     = rr[:action]
    r.priority   = rr[:priority]
    r.active     = rr[:active]
  end
end

puts "  ✓ #{routing_rules_data.size} routing rules"

# ─── SLA Policies ─────────────────────────────────────────────────────────────

sla_standard = SlaPolicy.find_or_create_by!(organization: org, name: "Standard SLA") do |s|
  s.first_response_minutes = 240   # 4 hours
  s.resolution_minutes     = 2880  # 48 hours
  s.active                 = true
end

sla_urgent = SlaPolicy.find_or_create_by!(organization: org, name: "Urgent SLA") do |s|
  s.first_response_minutes = 30
  s.resolution_minutes     = 480   # 8 hours
  s.active                 = true
end

sla_enterprise = SlaPolicy.find_or_create_by!(organization: org, name: "Enterprise SLA") do |s|
  s.first_response_minutes = 60
  s.resolution_minutes     = 1440  # 24 hours
  s.active                 = true
end

SlaPolicy.find_or_create_by!(organization: org, name: "Best Effort (Inactive)") do |s|
  s.first_response_minutes = 1440
  s.resolution_minutes     = nil
  s.active                 = false
end

# Apply SLA policies and set SLA fields on some conversations
[
  { phone: "+447700900006", policy: sla_urgent,     first_response_at: 50.minutes.ago, sla_breach_at: 30.minutes.from_now },
  { phone: "+447700900001", policy: sla_standard,   first_response_at: 2.9.hours.ago,  sla_breach_at: 20.hours.from_now },
  { phone: "+447700900007", policy: sla_standard,   first_response_at: 1.9.hours.ago,  sla_breach_at: 22.hours.from_now },
  { phone: "+447700900012", policy: sla_standard,   first_response_at: 1.day.ago,      sla_breach_at: nil },
  { phone: "+447700900002", policy: sla_enterprise, first_response_at: 5.hours.ago,    sla_breach_at: 19.hours.from_now },
].each do |sa|
  convo = Conversation.find_by(messaging_account: main_account, contact_phone_number: sa[:phone])
  next unless convo
  convo.update!(sla_policy: sa[:policy], first_response_at: sa[:first_response_at], sla_breach_at: sa[:sla_breach_at])
end

puts "  ✓ 4 SLA policies + assignments"

# ─── Scheduled Messages ───────────────────────────────────────────────────────

scheduled_messages_data = [
  { phone: "+447700900009", user: demo_user,   body: "Hi Ethan, just checking in — did you get a chance to process the payment for INV-0007? Let us know if you need any help.", scheduled_at: 1.day.from_now,  status: "pending" },
  { phone: "+447700900007", user: demo_user,   body: "Hi Lucas! Following up on your question about Stripe integration — yes, we have a native Stripe connector. Happy to set up a quick call?", scheduled_at: 3.hours.from_now, status: "pending" },
  { phone: "+447700900003", user: team_member, body: "Hi Noah, hope you're doing well! Just a quick reminder that our new feature update is live. Let me know if you'd like a walkthrough.", scheduled_at: 2.days.from_now,  status: "pending" },
  { phone: "+447700900010", user: demo_user,   body: "Hi Mia, just checking in — did you get a chance to discuss the annual plan with your team? We'd love to have you on board!", scheduled_at: 3.days.from_now,  status: "pending" },
  { phone: "+447700900001", user: team_member, body: "Hi Liam, great news — your parcel #AC-20045 has been dispatched and should arrive by Monday. Tracking link: https://track.acmecorp.example/AC-20045", scheduled_at: 2.hours.from_now, status: "pending" },
]

scheduled_messages_data.each do |sm|
  convo = Conversation.find_by(messaging_account: main_account, contact_phone_number: sm[:phone])
  next unless convo
  next if ScheduledMessage.exists?(conversation: convo, body: sm[:body])
  ScheduledMessage.create!(
    conversation: convo,
    user:         sm[:user],
    body:         sm[:body],
    scheduled_at: sm[:scheduled_at],
    status:       sm[:status]
  )
end

puts "  ✓ #{scheduled_messages_data.size} scheduled messages"

# ─── Broadcasts ───────────────────────────────────────────────────────────────

summer_template = MessageTemplate.find_by(messaging_account: main_account, name: "promo_summer_sale")
welcome_template = MessageTemplate.find_by(messaging_account: main_account, name: "welcome_message")

broadcast_sent = Broadcast.find_or_initialize_by(organization: org, name: "Summer Sale Promo — Dec 2026")
if broadcast_sent.new_record?
  broadcast_sent.assign_attributes(
    user:               demo_user,
    messaging_account:  main_account,
    status:             "completed",
    scheduled_at:       3.days.ago,
    started_at:         3.days.ago + 2.minutes,
    completed_at:       3.days.ago + 15.minutes,
    template_params:    { "1" => "20", "2" => "26" },
    total_recipients:   8,
    sent_count:         7,
    failed_count:       1
  )
  broadcast_sent.save!

  sent_phones   = ["+447700900001", "+447700900002", "+447700900003", "+447700900007", "+447700900008", "+447700900010", "+447700900012"]
  failed_phones = ["+447700900004"]

  sent_phones.each do |phone|
    contact = contacts[phone]
    next unless contact
    BroadcastRecipient.find_or_create_by!(broadcast: broadcast_sent, contact: contact) do |br|
      br.status = "sent"
    end
  end

  failed_phones.each do |phone|
    contact = contacts[phone]
    next unless contact
    BroadcastRecipient.find_or_create_by!(broadcast: broadcast_sent, contact: contact) do |br|
      br.status        = "failed"
      br.error_message = "Contact opted out — message not delivered."
    end
  end
end

broadcast_scheduled = Broadcast.find_or_initialize_by(organization: org, name: "December Newsletter")
if broadcast_scheduled.new_record?
  broadcast_scheduled.assign_attributes(
    user:               demo_user,
    messaging_account:  main_account,
    status:             "scheduled",
    scheduled_at:       5.days.from_now,
    template_params:    { "1" => "{{name}}" },
    total_recipients:   10,
    sent_count:         0,
    failed_count:       0
  )
  broadcast_scheduled.save!

  contacts.each_value do |contact|
    next unless contact.opted_in?
    BroadcastRecipient.find_or_create_by!(broadcast: broadcast_scheduled, contact: contact) do |br|
      br.status = "pending"
    end
  end
end

broadcast_draft = Broadcast.find_or_initialize_by(organization: org, name: "Win-Back Campaign Q1 2027")
if broadcast_draft.new_record?
  broadcast_draft.assign_attributes(
    user:              demo_user,
    messaging_account: main_account,
    status:            "draft",
    template_params:   {},
    total_recipients:  0,
    sent_count:        0,
    failed_count:      0
  )
  broadcast_draft.save!
end

puts "  ✓ 3 broadcasts (1 completed, 1 scheduled, 1 draft) with recipients"

# ─── Done ─────────────────────────────────────────────────────────────────────

puts ""
puts "Demo seed complete!"
puts "  Login:    demo@example.com"
puts "  Password: Demo1234!"
