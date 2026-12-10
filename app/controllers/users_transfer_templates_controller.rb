# frozen_string_literal: true

# Fork-only: admins move all of a user's templates (and with them, access to their submissions)
# to another user, for example when someone leaves (see FORK_CHANGES.md).
class UsersTransferTemplatesController < ApplicationController
  load_and_authorize_resource :user, id_param: :user_id

  before_action do
    authorize!(:transfer_templates, @user)
  end

  def edit
    @templates_count = templates.count
    @recipients = recipients

    render :edit, layout: 'plain'
  end

  def update
    recipient = recipients.find_by(id: params[:recipient_id])

    unless recipient
      return redirect_back fallback_location: settings_users_path, alert: 'Choose who gets the templates.'
    end

    count = 0

    Template.transaction do
      ids = templates.pluck(:id)
      count = ids.size

      # The new owner doesn't need a share on templates they now own.
      TemplateUserShare.where(template_id: ids, user_id: recipient.id).delete_all
      Template.where(id: ids).update_all(author_id: recipient.id, updated_at: Time.current)
    end

    recipient_name = recipient.full_name.presence || recipient.email

    redirect_back fallback_location: settings_users_path,
                  notice: "#{count} #{'template'.pluralize(count)} moved to #{recipient_name}."
  end

  private

  def templates
    Template.where(account_id: current_account.id, author_id: @user.id)
  end

  def recipients
    current_account.users.active
                   .where(role: [User::ADMIN_ROLE, User::EDITOR_ROLE])
                   .where.not(id: @user.id)
                   .order(:first_name, :last_name, :email)
  end
end
