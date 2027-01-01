# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2027_01_02_000002) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pgcrypto"

  create_table "active_storage_attachments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.uuid "record_id", null: false
    t.uuid "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "ai_conversations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "invoice_id"
    t.string "status", default: "active", null: false
    t.jsonb "draft_invoice", default: {}, null: false
    t.jsonb "missing_fields", default: [], null: false
    t.string "title"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invoice_id"], name: "index_ai_conversations_on_invoice_id"
    t.index ["user_id"], name: "index_ai_conversations_on_user_id"
  end

  create_table "ai_messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "ai_conversation_id", null: false
    t.string "role", null: false
    t.text "content", null: false
    t.jsonb "structured_data"
    t.jsonb "preview"
    t.string "status", default: "complete", null: false
    t.text "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ai_conversation_id", "created_at"], name: "index_ai_messages_on_ai_conversation_id_and_created_at"
    t.index ["ai_conversation_id"], name: "index_ai_messages_on_ai_conversation_id"
  end

  create_table "api_applications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "description"
    t.string "status", default: "active", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "organization_id", null: false
    t.index ["organization_id"], name: "index_api_applications_on_organization_id"
    t.index ["user_id"], name: "index_api_applications_on_user_id"
  end

  create_table "api_keys", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "token_last4", null: false
    t.datetime "expires_at", null: false
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_api_keys_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_keys_on_user_id"
  end

  create_table "api_tokens", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "api_application_id", null: false
    t.string "name"
    t.string "token_digest", null: false
    t.string "token_prefix", null: false
    t.jsonb "scopes", default: [], null: false
    t.datetime "last_used_at"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_application_id"], name: "index_api_tokens_on_api_application_id"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
  end

  create_table "api_webhook_deliveries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "webhook_event_id", null: false
    t.uuid "api_webhook_id", null: false
    t.string "status", default: "pending", null: false
    t.integer "attempts", default: 0, null: false
    t.integer "response_status"
    t.string "response_body"
    t.string "error_message"
    t.datetime "last_attempt_at"
    t.datetime "next_retry_at"
    t.datetime "delivered_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_webhook_id", "created_at"], name: "index_api_webhook_deliveries_on_webhook_created_at", order: { created_at: :desc }
    t.index ["status", "next_retry_at"], name: "index_api_webhook_deliveries_on_status_next_retry_at"
    t.index ["webhook_event_id"], name: "index_api_webhook_deliveries_on_webhook_event_id"
  end

  create_table "api_webhooks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "api_application_id", null: false
    t.string "url", null: false
    t.text "secret", null: false
    t.jsonb "events", default: [], null: false
    t.string "status", default: "active", null: false
    t.string "description"
    t.datetime "last_delivery_at"
    t.datetime "last_success_at"
    t.datetime "last_failure_at"
    t.integer "consecutive_failures", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_application_id"], name: "index_api_webhooks_on_api_application_id"
  end

  create_table "broadcast_recipients", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "broadcast_id", null: false
    t.uuid "contact_id", null: false
    t.string "status", default: "pending", null: false
    t.uuid "message_id"
    t.string "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "variables", default: {}, null: false
    t.datetime "sent_at"
    t.datetime "delivered_at"
    t.datetime "read_at"
    t.index ["broadcast_id", "contact_id"], name: "index_broadcast_recipients_on_broadcast_id_and_contact_id", unique: true
    t.index ["broadcast_id", "status"], name: "index_broadcast_recipients_on_broadcast_id_and_status"
    t.index ["broadcast_id"], name: "index_broadcast_recipients_on_broadcast_id"
    t.index ["contact_id"], name: "index_broadcast_recipients_on_contact_id"
    t.index ["message_id"], name: "index_broadcast_recipients_on_message_id"
  end

  create_table "broadcasts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.uuid "user_id", null: false
    t.uuid "messaging_account_id", null: false
    t.string "name", null: false
    t.string "status", default: "draft", null: false
    t.datetime "scheduled_at"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.jsonb "template_params", default: {}
    t.integer "total_recipients", default: 0, null: false
    t.integer "sent_count", default: 0, null: false
    t.integer "failed_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "message_template_id"
    t.integer "delivered_count", default: 0, null: false
    t.integer "read_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.string "pause_reason"
    t.datetime "paused_at"
    t.index ["message_template_id"], name: "index_broadcasts_on_message_template_id"
    t.index ["messaging_account_id"], name: "index_broadcasts_on_messaging_account_id"
    t.index ["organization_id"], name: "index_broadcasts_on_organization_id"
    t.index ["status", "scheduled_at"], name: "index_broadcasts_on_status_and_scheduled_at"
    t.index ["user_id"], name: "index_broadcasts_on_user_id"
  end

  create_table "business_profiles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "company_name", null: false
    t.string "email"
    t.string "phone"
    t.string "address_line1"
    t.string "address_line2"
    t.string "city"
    t.string "state"
    t.string "postal_code"
    t.string "country"
    t.string "tax_id"
    t.string "default_currency", default: "USD", null: false
    t.integer "default_payment_terms_days", default: 30, null: false
    t.string "invoice_prefix", default: "INV", null: false
    t.integer "next_invoice_number", default: 1, null: false
    t.string "brand_color"
    t.text "invoice_notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_business_profiles_on_user_id", unique: true
  end

  create_table "canned_responses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.string "shortcut", null: false
    t.string "name", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "shortcut"], name: "index_canned_responses_on_organization_id_and_shortcut", unique: true
    t.index ["organization_id"], name: "index_canned_responses_on_organization_id"
  end

  create_table "contacts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.string "phone_number", null: false
    t.string "name"
    t.string "email"
    t.text "notes"
    t.jsonb "custom_fields", default: {}
    t.string "tags", default: [], array: true
    t.boolean "opted_in", default: true, null: false
    t.datetime "opted_out_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "phone_number"], name: "index_contacts_on_organization_id_and_phone_number", unique: true
    t.index ["organization_id"], name: "index_contacts_on_organization_id"
    t.index ["tags"], name: "index_contacts_on_tags", using: :gin
  end

  create_table "conversation_status_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "conversation_id", null: false
    t.uuid "user_id"
    t.string "from_status"
    t.string "to_status", null: false
    t.string "reason"
    t.datetime "snoozed_until"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id", "created_at"], name: "idx_on_conversation_id_created_at_c4cb516bd5"
    t.index ["conversation_id"], name: "index_conversation_status_events_on_conversation_id"
    t.index ["user_id"], name: "index_conversation_status_events_on_user_id"
  end

  create_table "conversations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "messaging_account_id", null: false
    t.string "contact_phone_number", null: false
    t.string "contact_name"
    t.string "status", default: "open", null: false
    t.datetime "last_message_at"
    t.datetime "last_inbound_at"
    t.integer "unread_count", default: 0, null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "contact_id"
    t.uuid "assigned_user_id"
    t.datetime "resolved_at"
    t.datetime "snoozed_until"
    t.string "priority", default: "normal"
    t.uuid "sla_policy_id"
    t.datetime "first_response_at"
    t.datetime "sla_breach_at"
    t.uuid "team_id"
    t.index ["assigned_user_id"], name: "index_conversations_on_assigned_user_id"
    t.index ["contact_id"], name: "index_conversations_on_contact_id"
    t.index ["messaging_account_id", "contact_phone_number"], name: "index_conversations_on_account_and_contact", unique: true
    t.index ["messaging_account_id", "last_message_at"], name: "index_conversations_on_account_last_message", order: { last_message_at: :desc }
    t.index ["messaging_account_id"], name: "index_conversations_on_messaging_account_id"
    t.index ["sla_policy_id"], name: "index_conversations_on_sla_policy_id"
    t.index ["snoozed_until"], name: "index_conversations_on_snoozed_until_snoozed", where: "((status)::text = 'snoozed'::text)"
    t.index ["team_id"], name: "index_conversations_on_team_id"
  end

  create_table "customers", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "company_name"
    t.string "email"
    t.string "phone"
    t.string "billing_address_line1"
    t.string "billing_address_line2"
    t.string "billing_city"
    t.string "billing_state"
    t.string "billing_postal_code"
    t.string "billing_country"
    t.string "tax_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "email"], name: "index_customers_on_user_id_and_email"
    t.index ["user_id", "name"], name: "index_customers_on_user_id_and_name"
    t.index ["user_id"], name: "index_customers_on_user_id"
  end

  create_table "domain_checks", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "checker", null: false
    t.string "domain", null: false
    t.jsonb "options", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.jsonb "result"
    t.string "error_message"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_domain_checks_on_created_at"
    t.index ["user_id", "created_at"], name: "index_domain_checks_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_domain_checks_on_user_id"
  end

  create_table "email_verification_batches", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.integer "total_count", default: 0, null: false
    t.string "status", default: "pending", null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "smtp_check", default: false, null: false
    t.string "source", default: "manual", null: false
    t.string "filename"
    t.string "name", null: false
    t.uuid "api_key_id"
    t.string "api_key_name"
    t.string "tenant_id"
    t.string "callback_url"
    t.string "idempotency_key"
    t.jsonb "rejected", default: [], null: false
    t.datetime "failed_at"
    t.integer "duplicates_removed", default: 0, null: false
    t.index ["api_key_id"], name: "index_email_verification_batches_on_api_key_id"
    t.index ["user_id", "created_at"], name: "index_email_verification_batches_on_user_id_and_created_at"
    t.index ["user_id", "idempotency_key"], name: "index_email_verification_batches_on_user_and_idempotency_key", unique: true, where: "(idempotency_key IS NOT NULL)"
    t.index ["user_id", "tenant_id"], name: "index_email_verification_batches_on_user_id_and_tenant_id"
    t.index ["user_id"], name: "index_email_verification_batches_on_user_id"
  end

  create_table "email_verifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "email_verification_batch_id", null: false
    t.integer "position", default: 0, null: false
    t.string "email", null: false
    t.string "domain"
    t.string "status", default: "pending", null: false
    t.string "reason"
    t.jsonb "checks", default: {}, null: false
    t.jsonb "mail_servers", default: [], null: false
    t.jsonb "smtp_debug", default: [], null: false
    t.boolean "role_account", default: false, null: false
    t.boolean "free_provider", default: false, null: false
    t.integer "duration_ms"
    t.datetime "verified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "webhook_sent_at"
    t.index ["email", "verified_at"], name: "index_email_verifications_on_email_and_verified_at"
    t.index ["email_verification_batch_id", "position"], name: "index_email_verifications_on_batch_and_position"
    t.index ["email_verification_batch_id", "status"], name: "index_email_verifications_on_batch_and_status"
  end

  create_table "internal_notes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "conversation_id", null: false
    t.uuid "user_id", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id"], name: "index_internal_notes_on_conversation_id"
    t.index ["user_id"], name: "index_internal_notes_on_user_id"
  end

  create_table "invoice_line_items", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "invoice_id", null: false
    t.string "item_type", default: "product", null: false
    t.string "name", null: false
    t.text "description"
    t.decimal "quantity", precision: 12, scale: 2
    t.decimal "unit_price", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "discount_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.decimal "tax_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.decimal "amount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "discount_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "tax_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 12, scale: 2, default: "0.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invoice_id", "position"], name: "index_invoice_line_items_on_invoice_id_and_position"
    t.index ["invoice_id"], name: "index_invoice_line_items_on_invoice_id"
  end

  create_table "invoices", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "business_profile_id", null: false
    t.uuid "customer_id", null: false
    t.string "invoice_number", null: false
    t.date "invoice_date", null: false
    t.date "due_date", null: false
    t.string "currency", default: "USD", null: false
    t.string "payment_terms"
    t.integer "payment_terms_days"
    t.string "status", default: "draft", null: false
    t.string "discount_type", default: "fixed", null: false
    t.decimal "discount_value", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "tax_rate", precision: 5, scale: 2, default: "0.0", null: false
    t.decimal "subtotal", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "discount_total", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "tax_total", precision: 12, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 12, scale: 2, default: "0.0", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["business_profile_id"], name: "index_invoices_on_business_profile_id"
    t.index ["customer_id"], name: "index_invoices_on_customer_id"
    t.index ["user_id", "invoice_number"], name: "index_invoices_on_user_id_and_invoice_number", unique: true
    t.index ["user_id", "status"], name: "index_invoices_on_user_id_and_status"
    t.index ["user_id"], name: "index_invoices_on_user_id"
  end

  create_table "labelings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "label_id", null: false
    t.string "labelable_type", null: false
    t.uuid "labelable_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["label_id", "labelable_type", "labelable_id"], name: "index_labelings_uniqueness", unique: true
    t.index ["label_id"], name: "index_labelings_on_label_id"
    t.index ["labelable_type", "labelable_id"], name: "index_labelings_on_labelable"
  end

  create_table "labels", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.string "name", null: false
    t.string "color", default: "#6C63FF"
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "name"], name: "index_labels_on_organization_id_and_name", unique: true
    t.index ["organization_id"], name: "index_labels_on_organization_id"
  end

  create_table "memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.uuid "user_id", null: false
    t.string "role", default: "member", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "user_id"], name: "index_memberships_on_organization_id_and_user_id", unique: true
    t.index ["organization_id"], name: "index_memberships_on_organization_id"
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "message_media", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "message_id", null: false
    t.string "provider_media_id"
    t.string "mime_type"
    t.bigint "file_size"
    t.string "filename"
    t.text "caption"
    t.string "url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id"], name: "index_message_media_on_message_id", unique: true
  end

  create_table "message_templates", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "messaging_account_id", null: false
    t.string "name", null: false
    t.string "language", null: false
    t.string "category"
    t.string "waba_status"
    t.jsonb "components", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "organization_id"
    t.string "status", default: "draft"
    t.string "provider_id"
    t.string "parameter_format", default: "positional", null: false
    t.string "sub_category"
    t.string "rejection_reason"
    t.string "quality_score"
    t.string "previous_category"
    t.datetime "submitted_at"
    t.datetime "approved_at"
    t.datetime "last_edited_at"
    t.integer "edit_count_30d", default: 0, null: false
    t.uuid "created_by_id"
    t.index ["created_by_id"], name: "index_message_templates_on_created_by_id"
    t.index ["messaging_account_id", "name", "language"], name: "index_message_templates_on_account_name_language", unique: true
    t.index ["messaging_account_id"], name: "index_message_templates_on_messaging_account_id"
    t.index ["organization_id"], name: "index_message_templates_on_organization_id"
  end

  create_table "messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "conversation_id", null: false
    t.uuid "messaging_account_id", null: false
    t.string "provider", null: false
    t.string "external_id"
    t.string "direction", null: false
    t.string "message_type", default: "text", null: false
    t.string "status", default: "pending", null: false
    t.string "from_phone_number"
    t.string "to_phone_number"
    t.text "body"
    t.jsonb "payload", default: {}, null: false
    t.string "error_code"
    t.string "error_message"
    t.datetime "sent_at"
    t.datetime "delivered_at"
    t.datetime "read_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id", "created_at"], name: "index_messages_on_conversation_id_and_created_at"
    t.index ["conversation_id"], name: "index_messages_on_conversation_id"
    t.index ["messaging_account_id", "created_at"], name: "index_messages_on_account_created_at_desc", order: { created_at: :desc }
    t.index ["messaging_account_id", "status"], name: "index_messages_on_messaging_account_id_and_status"
    t.index ["messaging_account_id"], name: "index_messages_on_messaging_account_id"
    t.index ["provider", "external_id"], name: "index_messages_on_provider_external_id", unique: true, where: "(external_id IS NOT NULL)"
  end

  create_table "messaging_accounts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "channel", default: "whatsapp", null: false
    t.string "provider", null: false
    t.string "name", null: false
    t.string "phone_number"
    t.string "display_name"
    t.string "external_number_id"
    t.string "external_account_id"
    t.string "external_app_id"
    t.text "credentials"
    t.string "status", default: "pending", null: false
    t.string "webhook_status", default: "unverified", null: false
    t.datetime "token_expires_at"
    t.datetime "connection_checked_at"
    t.string "last_error"
    t.jsonb "settings", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "organization_id", null: false
    t.index ["organization_id", "channel"], name: "index_messaging_accounts_on_organization_id_and_channel"
    t.index ["organization_id"], name: "index_messaging_accounts_on_organization_id"
    t.index ["provider", "external_number_id"], name: "index_messaging_accounts_on_provider_external_number_id", unique: true, where: "(external_number_id IS NOT NULL)"
    t.index ["user_id", "channel"], name: "index_messaging_accounts_on_user_id_and_channel"
    t.index ["user_id", "provider", "phone_number"], name: "index_messaging_accounts_on_user_provider_phone", unique: true, where: "(phone_number IS NOT NULL)"
    t.index ["user_id"], name: "index_messaging_accounts_on_user_id"
  end

  create_table "notifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.uuid "user_id", null: false
    t.uuid "conversation_id", null: false
    t.uuid "message_id", null: false
    t.string "kind", default: "message_received", null: false
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id"], name: "index_notifications_on_conversation_id"
    t.index ["message_id"], name: "index_notifications_on_message_id"
    t.index ["organization_id"], name: "index_notifications_on_organization_id"
    t.index ["user_id", "message_id"], name: "index_notifications_on_user_id_and_message_id", unique: true
    t.index ["user_id", "organization_id", "created_at"], name: "idx_on_user_id_organization_id_created_at_98ef15da78"
    t.index ["user_id", "organization_id"], name: "index_notifications_unread", where: "(read_at IS NULL)"
  end

  create_table "organizations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "provider_webhook_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "provider", null: false
    t.string "signature"
    t.jsonb "payload", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.uuid "messaging_account_id"
    t.string "error_message"
    t.datetime "received_at", null: false
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["messaging_account_id", "received_at"], name: "index_provider_webhook_events_on_account_received_at", order: { received_at: :desc }
    t.index ["status", "received_at"], name: "index_provider_webhook_events_on_status_and_received_at"
  end

  create_table "routing_rules", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.string "name", null: false
    t.jsonb "conditions", default: []
    t.jsonb "action", default: {}
    t.integer "priority", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_routing_rules_on_organization_id"
  end

  create_table "scheduled_messages", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "conversation_id", null: false
    t.uuid "user_id", null: false
    t.text "body", null: false
    t.datetime "scheduled_at", null: false
    t.datetime "sent_at"
    t.string "status", default: "pending", null: false
    t.string "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id"], name: "index_scheduled_messages_on_conversation_id"
    t.index ["status", "scheduled_at"], name: "index_scheduled_messages_on_status_and_scheduled_at"
    t.index ["user_id"], name: "index_scheduled_messages_on_user_id"
  end

  create_table "sla_policies", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.string "name", null: false
    t.integer "first_response_minutes", null: false
    t.integer "resolution_minutes"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_sla_policies_on_organization_id"
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "team_memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "team_id", null: false
    t.uuid "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "user_id"], name: "index_team_memberships_on_team_id_and_user_id", unique: true
    t.index ["team_id"], name: "index_team_memberships_on_team_id"
    t.index ["user_id"], name: "index_team_memberships_on_user_id"
  end

  create_table "teams", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "organization_id", null: false
    t.string "name", null: false
    t.string "assignment_strategy", default: "manual", null: false
    t.uuid "last_assigned_user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "name"], name: "index_teams_on_organization_id_and_name", unique: true
    t.index ["organization_id"], name: "index_teams_on_organization_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "provider", default: "email", null: false
    t.string "uid", default: "", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.integer "reset_password_send_count", default: 0, null: false
    t.datetime "reset_password_cycle_started_at"
    t.datetime "remember_created_at"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.integer "confirmation_resend_count", default: 0, null: false
    t.string "first_name", null: false
    t.string "last_name"
    t.string "phone"
    t.json "tokens"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "smtp_check_enabled", default: false, null: false
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["uid", "provider"], name: "index_users_on_uid_and_provider", unique: true
  end

  create_table "webhook_deliveries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "email_verification_batch_id", null: false
    t.string "event_id", null: false
    t.string "event_type", null: false
    t.string "url", null: false
    t.text "body", null: false
    t.integer "results_count", default: 0, null: false
    t.string "status", default: "pending", null: false
    t.integer "attempts", default: 0, null: false
    t.integer "retry_count", default: 0, null: false
    t.integer "job_token", default: 0, null: false
    t.integer "last_response_code"
    t.string "last_error"
    t.datetime "last_attempt_at"
    t.datetime "next_attempt_at"
    t.datetime "delivered_at"
    t.jsonb "attempt_log", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email_verification_batch_id", "created_at"], name: "idx_on_email_verification_batch_id_created_at_1edd4376c7"
    t.index ["email_verification_batch_id"], name: "index_webhook_deliveries_on_email_verification_batch_id"
    t.index ["event_id"], name: "index_webhook_deliveries_on_event_id", unique: true
  end

  create_table "webhook_endpoints", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "url", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "url"], name: "index_webhook_endpoints_on_user_id_and_url", unique: true
    t.index ["user_id"], name: "index_webhook_endpoints_on_user_id"
  end

  create_table "webhook_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "api_application_id", null: false
    t.string "event_type", null: false
    t.string "resource_type", null: false
    t.uuid "resource_id"
    t.jsonb "payload", null: false
    t.datetime "created_at", null: false
    t.index ["api_application_id", "created_at"], name: "index_webhook_events_on_app_created_at", order: { created_at: :desc }
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "ai_conversations", "invoices"
  add_foreign_key "ai_conversations", "users"
  add_foreign_key "ai_messages", "ai_conversations"
  add_foreign_key "api_applications", "organizations", on_delete: :restrict
  add_foreign_key "api_applications", "users", on_delete: :cascade
  add_foreign_key "api_keys", "users", on_delete: :cascade
  add_foreign_key "api_tokens", "api_applications", on_delete: :cascade
  add_foreign_key "api_webhook_deliveries", "api_webhooks", on_delete: :cascade
  add_foreign_key "api_webhook_deliveries", "webhook_events", on_delete: :cascade
  add_foreign_key "api_webhooks", "api_applications", on_delete: :cascade
  add_foreign_key "broadcast_recipients", "broadcasts"
  add_foreign_key "broadcast_recipients", "contacts"
  add_foreign_key "broadcast_recipients", "messages"
  add_foreign_key "broadcasts", "message_templates"
  add_foreign_key "broadcasts", "messaging_accounts"
  add_foreign_key "broadcasts", "organizations"
  add_foreign_key "broadcasts", "users"
  add_foreign_key "business_profiles", "users"
  add_foreign_key "canned_responses", "organizations"
  add_foreign_key "contacts", "organizations"
  add_foreign_key "conversation_status_events", "conversations"
  add_foreign_key "conversation_status_events", "users"
  add_foreign_key "conversations", "contacts"
  add_foreign_key "conversations", "messaging_accounts", on_delete: :cascade
  add_foreign_key "conversations", "sla_policies"
  add_foreign_key "conversations", "teams", on_delete: :nullify
  add_foreign_key "conversations", "users", column: "assigned_user_id"
  add_foreign_key "customers", "users"
  add_foreign_key "domain_checks", "users", on_delete: :cascade
  add_foreign_key "email_verification_batches", "api_keys", on_delete: :nullify
  add_foreign_key "email_verification_batches", "users", on_delete: :cascade
  add_foreign_key "email_verifications", "email_verification_batches", on_delete: :cascade
  add_foreign_key "internal_notes", "conversations"
  add_foreign_key "internal_notes", "users"
  add_foreign_key "invoice_line_items", "invoices"
  add_foreign_key "invoices", "business_profiles"
  add_foreign_key "invoices", "customers"
  add_foreign_key "invoices", "users"
  add_foreign_key "labelings", "labels"
  add_foreign_key "labels", "organizations"
  add_foreign_key "memberships", "organizations", on_delete: :cascade
  add_foreign_key "memberships", "users", on_delete: :cascade
  add_foreign_key "message_media", "messages", on_delete: :cascade
  add_foreign_key "message_templates", "messaging_accounts", on_delete: :cascade
  add_foreign_key "message_templates", "organizations"
  add_foreign_key "message_templates", "users", column: "created_by_id"
  add_foreign_key "messages", "conversations", on_delete: :cascade
  add_foreign_key "messages", "messaging_accounts", on_delete: :cascade
  add_foreign_key "messaging_accounts", "organizations", on_delete: :restrict
  add_foreign_key "messaging_accounts", "users", on_delete: :restrict
  add_foreign_key "notifications", "conversations", on_delete: :cascade
  add_foreign_key "notifications", "messages", on_delete: :cascade
  add_foreign_key "notifications", "organizations", on_delete: :cascade
  add_foreign_key "notifications", "users", on_delete: :cascade
  add_foreign_key "provider_webhook_events", "messaging_accounts", on_delete: :nullify
  add_foreign_key "routing_rules", "organizations"
  add_foreign_key "scheduled_messages", "conversations"
  add_foreign_key "scheduled_messages", "users"
  add_foreign_key "sla_policies", "organizations"
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "team_memberships", "teams", on_delete: :cascade
  add_foreign_key "team_memberships", "users", on_delete: :cascade
  add_foreign_key "teams", "organizations"
  add_foreign_key "webhook_deliveries", "email_verification_batches", on_delete: :cascade
  add_foreign_key "webhook_endpoints", "users", on_delete: :cascade
  add_foreign_key "webhook_events", "api_applications", on_delete: :cascade
end
