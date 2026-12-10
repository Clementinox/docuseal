# frozen_string_literal: true

# Fork-only: shares one template with one staff member (see FORK_CHANGES.md).
#
# == Schema Information
#
# Table name: template_user_shares
#
#  id          :bigint           not null, primary key
#  ability     :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  template_id :bigint           not null
#  user_id     :bigint           not null
#
# Indexes
#
#  index_template_user_shares_on_template_id_and_user_id  (template_id,user_id) UNIQUE
#  index_template_user_shares_on_user_id                  (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (template_id => templates.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
class TemplateUserShare < ApplicationRecord
  ABILITIES = [
    VIEW_ABILITY = 'view',
    EDIT_ABILITY = 'edit'
  ].freeze

  belongs_to :template
  belongs_to :user

  validates :ability, inclusion: { in: ABILITIES }
  validates :user_id, uniqueness: { scope: :template_id }
end
