# Accounts connected before auto-naming were all saved as "WhatsApp Account".
# Give them the business name Meta reported (display_name), or the number.
class RenamePlaceholderWhatsappAccounts < ActiveRecord::Migration[8.0]
  def up
    execute <<~SQL
      UPDATE messaging_accounts
      SET name = COALESCE(NULLIF(display_name, ''), NULLIF(phone_number, ''), name)
      WHERE channel = 'whatsapp' AND name = 'WhatsApp Account'
    SQL
  end

  def down
    # Irreversible by design: the old name was a placeholder.
  end
end
