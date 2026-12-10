# frozen_string_literal: true

# Fork-only: share a template with specific staff members (see FORK_CHANGES.md).
class TemplateUserSharesController < ApplicationController
  load_and_authorize_resource :template

  before_action do
    authorize!(:share, @template)
  end

  def show
    @users = shareable_users
    @shares = TemplateUserShare.where(template_id: @template.id).index_by(&:user_id)

    render :show, layout: 'plain'
  end

  def update
    users = shareable_users.index_by(&:id)
    abilities = params.fetch(:shares, {}).permit(*users.keys.map(&:to_s)).to_h

    TemplateUserShare.transaction do
      users.each_value do |user|
        ability = normalize_ability(abilities[user.id.to_s], user)
        share = TemplateUserShare.find_or_initialize_by(template_id: @template.id, user_id: user.id)

        if ability
          share.update!(ability:)
        elsif share.persisted?
          share.destroy!
        end
      end
    end

    redirect_back fallback_location: template_path(@template), notice: 'Sharing has been updated.'
  end

  private

  # Admins already see everything, and the owner can't share with themselves.
  def shareable_users
    current_account.users.active
                   .where(role: [User::EDITOR_ROLE, User::VIEWER_ROLE])
                   .where.not(id: @template.author_id)
                   .order(:first_name, :last_name, :email)
  end

  # Viewers can never edit, so an "edit" share for a viewer is stored as "view".
  def normalize_ability(value, user)
    return unless value.in?(TemplateUserShare::ABILITIES)
    return TemplateUserShare::VIEW_ABILITY if user.role == User::VIEWER_ROLE

    value
  end
end
