# frozen_string_literal: true

require 'jwt'

# Sign in with any OpenID Connect provider (Google Workspace, Microsoft Entra,
# Authentik, Keycloak, ...). Configured with environment variables:
#
#   OIDC_ISSUER          https://accounts.google.com
#   OIDC_CLIENT_ID       client ID from the provider
#   OIDC_CLIENT_SECRET   client secret from the provider
#   OIDC_ALLOWED_DOMAINS optional, comma separated email domains (example.org)
#   OIDC_BUTTON_LABEL    optional, defaults to "Sign in with SSO"
#
# Only existing, active DocuSeal users can sign in. Accounts are never created.
module OidcSso
  ALGORITHMS = %w[RS256 RS384 RS512 PS256 PS384 PS512 ES256 ES384 ES512].freeze
  CACHE_TTL = 1.hour

  Error = Class.new(StandardError)

  module_function

  def enabled?
    configured? && !missing_google_domain?
  end

  def configured?
    issuer.present? && client_id.present? && client_secret.present?
  end

  # Without a domain, any personal Google account that uses a staff email address
  # (a Google "conflicting account") could sign in, so Google requires one.
  def missing_google_domain?
    google? && allowed_domains.blank?
  end

  def issuer
    ENV.fetch('OIDC_ISSUER', '').strip.delete_suffix('/')
  end

  def client_id
    ENV.fetch('OIDC_CLIENT_ID', '').strip
  end

  def client_secret
    ENV.fetch('OIDC_CLIENT_SECRET', '').strip
  end

  def button_label
    ENV.fetch('OIDC_BUTTON_LABEL', nil).presence || 'Sign in with SSO'
  end

  def allowed_domains
    ENV.fetch('OIDC_ALLOWED_DOMAINS', '').split(',').map { |d| d.strip.downcase.delete_prefix('@') }.compact_blank
  end

  def google?
    issuer == 'https://accounts.google.com'
  end

  def authorize_url(redirect_uri:, state:, nonce:, code_verifier:)
    params = {
      response_type: 'code',
      client_id:,
      redirect_uri:,
      scope: 'openid email profile',
      state:,
      nonce:,
      code_challenge: code_challenge(code_verifier),
      code_challenge_method: 'S256',
      prompt: 'select_account'
    }

    params[:hd] = allowed_domains.first if google? && allowed_domains.size == 1

    uri = URI(discovery.fetch('authorization_endpoint'))
    uri.query = [uri.query.presence, params.to_query].compact.join('&')
    uri.to_s
  end

  # Exchanges the authorization code and returns the verified ID token claims.
  def claims_from_code(code:, redirect_uri:, nonce:, code_verifier:)
    resp = Faraday.post(discovery.fetch('token_endpoint')) do |req|
      req.options.timeout = 15
      req.headers['Accept'] = 'application/json'
      req.headers['Content-Type'] = 'application/x-www-form-urlencoded'
      req.body = URI.encode_www_form(grant_type: 'authorization_code', code:, redirect_uri:,
                                     client_id:, client_secret:, code_verifier:)
    end

    raise Error, "Token request failed (HTTP #{resp.status})" unless resp.success?

    id_token = JSON.parse(resp.body)['id_token']

    raise Error, 'No ID token returned' if id_token.blank?

    verify_id_token(id_token, nonce:)
  rescue Faraday::Error, JSON::ParserError => e
    raise Error, "Token request failed: #{e.class}"
  end

  # PKCE (RFC 7636): ties the authorization code to this browser session.
  def code_challenge(code_verifier)
    Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false)
  end

  def verify_id_token(id_token, nonce:)
    claims = decode_id_token(id_token)

    raise Error, 'Invalid issuer' unless claims['iss'].to_s.delete_suffix('/') == issuer
    raise Error, 'Invalid audience' unless Array.wrap(claims['aud']).include?(client_id)
    raise Error, 'Invalid nonce' unless nonce.present? &&
                                        ActiveSupport::SecurityUtils.secure_compare(claims['nonce'].to_s, nonce)

    claims
  end

  def decode_id_token(id_token)
    decode_with_jwks(id_token, jwks)
  rescue JWT::DecodeError
    # The provider may have rotated its keys: reload them once.
    begin
      decode_with_jwks(id_token, jwks(force: true))
    rescue JWT::DecodeError => e
      raise Error, "Invalid ID token: #{e.message}"
    end
  end

  def decode_with_jwks(id_token, keys)
    JWT.decode(id_token, nil, true, algorithms: ALGORITHMS, jwks: keys)[0]
  end

  # Returns the email if the claims belong to an allowed, verified address.
  def email_from_claims(claims)
    email = claims['email'].to_s.strip.downcase

    raise Error, 'The provider did not return an email address' if email.blank?
    raise Error, 'Email address is not verified' if claims.key?('email_verified') && !truthy?(claims['email_verified'])

    if allowed_domains.present?
      domain = email.split('@').last

      raise Error, 'Email domain is not allowed' unless allowed_domains.include?(domain)

      if google? && claims['hd'].to_s.downcase != domain
        raise Error, 'Only Google Workspace accounts of the allowed domain can sign in'
      end
    end

    email
  end

  def truthy?(value)
    value == true || value.to_s == 'true'
  end

  def discovery
    Rails.cache.fetch(['oidc_discovery', issuer], expires_in: CACHE_TTL) do
      fetch_json("#{issuer}/.well-known/openid-configuration")
    end
  end

  def jwks(force: false)
    Rails.cache.fetch(['oidc_jwks', issuer], expires_in: CACHE_TTL, force:) do
      fetch_json(discovery.fetch('jwks_uri'))
    end.deep_symbolize_keys
  end

  def fetch_json(url)
    resp = Faraday.get(url) { |req| req.options.timeout = 15 }

    raise Error, "Could not load #{url} (HTTP #{resp.status})" unless resp.success?

    JSON.parse(resp.body)
  rescue Faraday::Error, JSON::ParserError => e
    raise Error, "Could not load #{url}: #{e.message}"
  end
end
