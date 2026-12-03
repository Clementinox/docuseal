# frozen_string_literal: true

describe 'OIDC sign in' do
  around { |example| with_oidc_env { example.run } }

  before { stub_oidc_provider }

  def start_sign_in
    get '/auth/oidc'

    expect(response).to have_http_status(:redirect)

    query = Rack::Utils.parse_query(URI(response.location).query)

    stub_oidc_provider(id_token: oidc_id_token(nonce: query['nonce']))

    query
  end

  it 'redirects to the provider' do
    get '/auth/oidc'

    expect(response.location).to start_with('https://accounts.google.com/o/oauth2/v2/auth?')
  end

  it 'signs in an existing user' do
    user = create(:user, email: 'staff@example.org')
    query = start_sign_in

    get '/auth/oidc/callback', params: { code: 'code', state: query['state'] }

    expect(response).to redirect_to('/')
    expect(controller.current_user).to eq(user)
  end

  it 'does not create unknown users' do
    query = start_sign_in

    expect do
      get '/auth/oidc/callback', params: { code: 'code', state: query['state'] }
    end.not_to change(User, :count)

    expect(response).to redirect_to('/sign_in')
    expect(flash[:alert]).to include('No active DocuSeal user')
  end

  it 'rejects archived users' do
    create(:user, email: 'staff@example.org', archived_at: Time.current)
    query = start_sign_in

    get '/auth/oidc/callback', params: { code: 'code', state: query['state'] }

    expect(response).to redirect_to('/sign_in')
    expect(controller.current_user).to be_nil
  end

  it 'sends the PKCE verifier with the token request' do
    create(:user, email: 'staff@example.org')
    query = start_sign_in

    get '/auth/oidc/callback', params: { code: 'code', state: query['state'] }

    expect(
      a_request(:post, 'https://oauth2.googleapis.com/token').with do |req|
        verifier = Rack::Utils.parse_query(req.body)['code_verifier']

        verifier.present? && OidcSso.code_challenge(verifier) == query['code_challenge']
      end
    ).to have_been_made
  end

  it 'only redirects back to paths on this site' do
    create(:user, email: 'staff@example.org')

    ['//evil.example', '/\\evil.example', 'https://evil.example'].each do |redir|
      get '/auth/oidc', params: { redir: }
      query = Rack::Utils.parse_query(URI(response.location).query)
      stub_oidc_provider(id_token: oidc_id_token(nonce: query['nonce']))

      get '/auth/oidc/callback', params: { code: 'code', state: query['state'] }

      expect(response).to redirect_to('/')
    end
  end

  it 'redirects back to the requested page' do
    create(:user, email: 'staff@example.org')

    get '/auth/oidc', params: { redir: '/templates' }
    query = Rack::Utils.parse_query(URI(response.location).query)
    stub_oidc_provider(id_token: oidc_id_token(nonce: query['nonce']))

    get '/auth/oidc/callback', params: { code: 'code', state: query['state'] }

    expect(response).to redirect_to('/templates')
  end

  it 'does not show text from the callback URL' do
    get '/auth/oidc/callback', params: { error: 'access_denied', error_description: 'Call 555-0100 to unlock' }

    expect(response).to redirect_to('/sign_in')
    expect(flash[:alert]).not_to include('555-0100')
  end

  it 'rejects a callback with the wrong state' do
    create(:user, email: 'staff@example.org')
    start_sign_in

    get '/auth/oidc/callback', params: { code: 'code', state: 'forged' }

    expect(response).to redirect_to('/sign_in')
    expect(controller.current_user).to be_nil
  end
end
