# Development-only fixtures for whatsappmessanger_fe/e2e/wa015-realtime.spec.ts.
# Usage: E2E_PW=... bin/rails runner script/e2e_seed_wa015.rb
# Idempotent. Uses its own organization, and the account's credentials are fake.
abort "development only" unless Rails.env.development?
pw = ENV.fetch("E2E_PW")

org = Organization.find_or_create_by!(name: "WA015 E2E")
user = User.find_or_initialize_by(email: "wa015-e2e@example.com")
user.assign_attributes(uid: user.email, provider: "email", first_name: "WA015", last_name: "Tester",
                       password: pw, password_confirmation: pw, confirmed_at: Time.current)
user.save!
Membership.find_or_create_by!(user: user, organization: org) { |m| m.role = "owner" }

account = MessagingAccount.find_or_initialize_by(organization: org, external_number_id: "wa015000000001")
account.assign_attributes(user: user, channel: "whatsapp", provider: "meta_whatsapp", name: "WA015 Test Number",
                          phone_number: "+15550150001", display_name: "WA015 Shop", external_account_id: "wa015waba",
                          status: "connected", credentials: { access_token: "wa015-fake-token" }.to_json, settings: {})
account.save!

# Start clean, so the spec's counts are exact. One contact has a photo.
account.conversations.destroy_all
pixel = "data:image/gif;base64,R0lGODlhAQABAIAAAP8AAP///yH5BAAAAAAALAAAAAABAAEAAAICRAEAOw=="
account.conversations.create!(contact_phone_number: "15550151001", contact_name: "Ayesha Photo",
                              metadata: { "contact_avatar_url" => pixel })
account.conversations.create!(contact_phone_number: "15550151002", contact_name: "Bilal Plain")

puts "seeded org=#{org.id} account=#{account.id}"
