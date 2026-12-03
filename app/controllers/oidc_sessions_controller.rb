# frozen_string_literal: true

class OidcSessionsController < ApplicationController
  skip_before_action :authenticate_user!
  skip_before_action :maybe_redirect_to_setup
  skip_authorization_check

  before_action :ensure_enabled

  def new
    session[:oidc_state] = SecureRandom.urlsafe_base64(32)
    session[:oidc_nonce] = SecureRandom.urlsafe_base64(32)
    session[:oidc_verifier] = SecureRandom.urlsafe_base64(48)
    session[:oidc_redir] = params[:redir] if params[:redir].present?

    redirect_to OidcSso.authorize_url(redirect_uri:, state: session[:oidc_state], nonce: session[:oidc_nonce],
                                      code_verifier: session[:oidc_verifier]),
                allow_other_host: true
  rescue OidcSso::Error => e
    sign_in_failed(e)
  end

  def callback
    state = session.delete(:oidc_state)
    nonce = session.delete(:oidc_nonce)
    verifier = session.delete(:oidc_verifier)
    redir = session.delete(:oidc_redir)

    # Don't show the provider's error text: anyone can put text in this URL.
    raise OidcSso::Error, 'Sign in was cancelled or failed, please try again' if params[:error].present?

    unless state.present? && ActiveSupport::SecurityUtils.secure_compare(params[:state].to_s, state)
      raise OidcSso::Error, 'Sign in request expired, please try again'
    end

    claims = OidcSso.claims_from_code(code: params[:code].to_s, redirect_uri:, nonce:, code_verifier: verifier)
    email = OidcSso.email_from_claims(claims)
    user = User.find_by(email:)

    unless user&.active_for_authentication?
      raise OidcSso::Error, "No active DocuSeal user for #{email}. Ask an admin to add you first."
    end

    sign_in(:user, user)

    redirect_to safe_redirect_path(redir) || root_path
  rescue OidcSso::Error => e
    sign_in_failed(e)
  end

  private

  def ensure_enabled
    redirect_to new_user_session_path unless OidcSso.enabled?
  end

  def redirect_uri
    oidc_callback_url
  end

  def safe_redirect_path(redir)
    return if redir.blank?

    # Only same-site paths: "//host" and "/\\host" would send the user to another site.
    redir.match?(%r{\A/(?![/\\])}) && !redir.match?(/[\\\s]/) ? redir : nil
  end

  def sign_in_failed(error)
    Rails.logger.warn("OIDC sign in failed: #{error.message}")

    redirect_to new_user_session_path, alert: error.message
  end
end
