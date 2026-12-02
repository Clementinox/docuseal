# frozen_string_literal: true

module OidcTestHelper
  OIDC_TEST_ISSUER = 'https://accounts.google.com'
  OIDC_TEST_ENV = {
    'OIDC_ISSUER' => OIDC_TEST_ISSUER,
    'OIDC_CLIENT_ID' => 'test-client-id',
    'OIDC_CLIENT_SECRET' => 'test-client-secret',
    'OIDC_ALLOWED_DOMAINS' => 'example.org'
  }.freeze

  def with_oidc_env(env = OIDC_TEST_ENV)
    previous = env.keys.index_with { |k| ENV.fetch(k, nil) }
    env.each { |k, v| ENV[k] = v }
    yield
  ensure
    previous.each do |key, value|
      if value.nil?
        ENV.delete(key)
      else
        ENV[key] = value
      end
    end
  end

  def oidc_rsa_key
    @oidc_rsa_key ||= OpenSSL::PKey::RSA.generate(2048)
  end

  def oidc_jwks
    { keys: [JWT::JWK.new(oidc_rsa_key, kid: 'test-key').export.merge(alg: 'RS256', use: 'sig')] }
  end

  def oidc_id_token(claims = {})
    payload = {
      iss: OIDC_TEST_ISSUER,
      aud: 'test-client-id',
      sub: '1234567890',
      email: 'staff@example.org',
      email_verified: true,
      hd: 'example.org',
      nonce: 'test-nonce',
      iat: Time.now.to_i,
      exp: 10.minutes.from_now.to_i
    }.merge(claims)

    JWT.encode(payload, oidc_rsa_key, 'RS256', { kid: 'test-key' })
  end

  def stub_oidc_provider(id_token: oidc_id_token)
    stub_request(:get, "#{OIDC_TEST_ISSUER}/.well-known/openid-configuration")
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: {
        issuer: OIDC_TEST_ISSUER,
        authorization_endpoint: "#{OIDC_TEST_ISSUER}/o/oauth2/v2/auth",
        token_endpoint: 'https://oauth2.googleapis.com/token',
        jwks_uri: 'https://www.googleapis.com/oauth2/v3/certs'
      }.to_json)

    stub_request(:get, 'https://www.googleapis.com/oauth2/v3/certs')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: oidc_jwks.to_json)

    stub_request(:post, 'https://oauth2.googleapis.com/token')
      .to_return(status: 200, headers: { 'Content-Type' => 'application/json' },
                 body: { id_token:, access_token: 'token', token_type: 'Bearer' }.to_json)
  end
end

RSpec.configure do |config|
  config.include OidcTestHelper
end
