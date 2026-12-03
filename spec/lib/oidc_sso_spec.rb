# frozen_string_literal: true

RSpec.describe OidcSso do
  around { |example| with_oidc_env { example.run } }

  before { stub_oidc_provider }

  it 'is enabled when issuer, client id and secret are set' do
    expect(described_class.enabled?).to be(true)
  end

  it 'is disabled for Google without an allowed domain' do
    with_oidc_env(OidcTestHelper::OIDC_TEST_ENV.merge('OIDC_ALLOWED_DOMAINS' => '')) do
      expect(described_class.configured?).to be(true)
      expect(described_class.enabled?).to be(false)
    end
  end

  it 'reports a network error during the token request as a sign in error' do
    stub_request(:post, 'https://oauth2.googleapis.com/token').to_timeout

    expect do
      described_class.claims_from_code(code: 'code', redirect_uri: 'https://sign.example.org/auth/oidc/callback',
                                       nonce: 'test-nonce', code_verifier: 'verifier')
    end.to raise_error(OidcSso::Error)
  end

  it 'builds the authorization url from the discovery document' do
    url = described_class.authorize_url(redirect_uri: 'https://sign.example.org/auth/oidc/callback',
                                        state: 'state', nonce: 'nonce', code_verifier: 'verifier')
    query = Rack::Utils.parse_query(URI(url).query)

    expect(url).to start_with('https://accounts.google.com/o/oauth2/v2/auth?')
    expect(query).to include('client_id' => 'test-client-id', 'state' => 'state', 'nonce' => 'nonce',
                             'scope' => 'openid email profile', 'hd' => 'example.org',
                             'code_challenge_method' => 'S256',
                             'code_challenge' => described_class.code_challenge('verifier'))
  end

  it 'verifies a valid id token' do
    claims = described_class.verify_id_token(oidc_id_token, nonce: 'test-nonce')

    expect(claims['email']).to eq('staff@example.org')
  end

  it 'rejects an id token with a wrong nonce' do
    expect { described_class.verify_id_token(oidc_id_token, nonce: 'other') }
      .to raise_error(OidcSso::Error, /nonce/)
  end

  it 'rejects an id token for another client' do
    expect { described_class.verify_id_token(oidc_id_token(aud: 'other-client'), nonce: 'test-nonce') }
      .to raise_error(OidcSso::Error, /audience/)
  end

  it 'rejects an id token signed with another key' do
    token = JWT.encode({ iss: OidcTestHelper::OIDC_TEST_ISSUER, aud: 'test-client-id', nonce: 'test-nonce',
                         exp: 10.minutes.from_now.to_i },
                       OpenSSL::PKey::RSA.generate(2048), 'RS256', { kid: 'test-key' })

    expect { described_class.verify_id_token(token, nonce: 'test-nonce') }.to raise_error(OidcSso::Error)
  end

  it 'rejects an expired id token' do
    expect { described_class.verify_id_token(oidc_id_token(exp: 1.minute.ago.to_i), nonce: 'test-nonce') }
      .to raise_error(OidcSso::Error)
  end

  it 'only allows verified emails of the allowed domain' do
    expect(described_class.email_from_claims('email' => 'Staff@Example.org', 'email_verified' => true,
                                             'hd' => 'example.org')).to eq('staff@example.org')

    expect { described_class.email_from_claims('email' => 'someone@gmail.com', 'email_verified' => true) }
      .to raise_error(OidcSso::Error, /domain/)
    expect { described_class.email_from_claims('email' => 'staff@example.org', 'email_verified' => false) }
      .to raise_error(OidcSso::Error, /verified/)
    expect { described_class.email_from_claims('email' => 'staff@example.org', 'email_verified' => true) }
      .to raise_error(OidcSso::Error, /Google Workspace/)
  end
end
