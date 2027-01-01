# Development-only fixtures for whatsappmessanger_fe/e2e/wa019-broadcasts.spec.ts.
# Usage: E2E_PW=... bin/rails runner script/e2e_seed_wa019.rb
# Idempotent. The account's credentials are fake, so nothing can reach Meta.
abort "development only" unless Rails.env.development?
pw = ENV.fetch("E2E_PW")

demo = User.find_by!(email: "demo@example.com")
org  = demo.organizations.first

user = User.find_or_initialize_by(email: "wa019-e2e@example.com")
user.assign_attributes(uid: user.email, provider: "email", first_name: "WA019", last_name: "Tester",
                       password: pw, password_confirmation: pw, confirmed_at: Time.current)
user.save!
Membership.find_or_create_by!(user: user, organization: org) { |m| m.role = "admin" }

account = MessagingAccount.find_or_initialize_by(organization: org, external_number_id: "wa019000000001")
account.assign_attributes(user: demo, channel: "whatsapp", provider: "meta_whatsapp", name: "WA019 Test Number",
                          phone_number: "+15550190001", display_name: "WA019", external_account_id: "wa019waba",
                          status: "connected", credentials: { access_token: "wa019-fake-token" }.to_json, settings: {})
account.save!

{ "wa019_winter_sale" => "approved", "wa019_pending_promo" => "pending" }.each do |name, status|
  t = MessageTemplate.find_or_initialize_by(messaging_account: account, name: name, language: "en")
  t.assign_attributes(organization: org, category: "marketing", status: status, parameter_format: "positional",
                      components: [ { "type" => "BODY", "text" => "Hi {{1}}, winter sale ends {{2}}!" } ])
  t.save!
end

3.times do |i|
  c = org.contacts.find_or_initialize_by(phone_number: "+1555019#{1000 + i}")
  c.update!(name: "WA019 Buyer #{i}", tags: [ "wa019vip" ], opted_in: true, opted_out_at: nil)
end
org.contacts.find_or_initialize_by(phone_number: "+15550199999")
   .update!(name: "WA019 Opted Out", tags: [ "wa019vip" ], opted_in: false, opted_out_at: Time.current)

puts "seeded org=#{org.id} account=#{account.id}"
