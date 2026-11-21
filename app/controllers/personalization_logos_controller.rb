# frozen_string_literal: true

class PersonalizationLogosController < ApplicationController
  before_action :authorize_logo!

  def create
    file = params[:file]
    content_type = detect_content_type(file)

    if content_type.blank? || file.size > Account::LOGO_MAX_SIZE
      return redirect_to settings_personalization_path, alert: I18n.t('unable_to_save')
    end

    current_account.logo.attach(io: file.open, filename: file.original_filename, content_type:)

    redirect_to settings_personalization_path, notice: I18n.t('settings_have_been_saved')
  end

  def destroy
    current_account.logo.purge

    redirect_to settings_personalization_path, notice: I18n.t('settings_have_been_saved')
  end

  private

  def authorize_logo!
    authorize!(:manage, current_account)
    authorize!(:manage, :custom_logo)
  end

  def detect_content_type(file)
    return unless file.is_a?(ActionDispatch::Http::UploadedFile)

    content_type = Marcel::MimeType.for(file.open, name: file.original_filename)

    content_type if Account::LOGO_CONTENT_TYPES.include?(content_type)
  end
end
