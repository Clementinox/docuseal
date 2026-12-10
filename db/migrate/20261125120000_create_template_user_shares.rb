# frozen_string_literal: true

# Fork-only: per-user template sharing (see FORK_CHANGES.md).
# The timestamp is older than upstream's latest migration on purpose, so db/schema.rb keeps
# upstream's version line and the weekly upstream merge doesn't conflict. Rails still runs it,
# because it isn't in schema_migrations yet.
class CreateTemplateUserShares < ActiveRecord::Migration[8.1]
  def change
    create_table :template_user_shares do |t|
      t.references :template, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, index: true, foreign_key: { on_delete: :cascade }
      t.string :ability, null: false

      t.timestamps
    end

    add_index :template_user_shares, %i[template_id user_id], unique: true
  end
end
