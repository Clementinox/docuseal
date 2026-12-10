# frozen_string_literal: true

# Fork-only: private templates, sharing with staff, admin "Mine" filter and template transfer.
describe 'Private templates' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account:) }
  let(:editor) { create(:user, account:, role: User::EDITOR_ROLE, first_name: 'Erin') }
  let!(:other_editor) { create(:user, account:, role: User::EDITOR_ROLE, first_name: 'Owen') }
  let!(:viewer) { create(:user, account:, role: User::VIEWER_ROLE, first_name: 'Vera') }
  let!(:admin_template) { create(:template, account:, author: admin, name: 'Admin waiver', attachment_count: 0) }
  let!(:editor_template) { create(:template, account:, author: editor, name: 'Erin form', attachment_count: 0) }

  describe 'templates dashboard' do
    it 'shows editors only their own templates' do
      sign_in(editor)

      get templates_path

      expect(response.body).to include('Erin form')
      expect(response.body).not_to include('Admin waiver')
    end

    it 'shows editors templates shared with them' do
      TemplateUserShare.create!(template: admin_template, user: editor, ability: TemplateUserShare::VIEW_ABILITY)
      sign_in(editor)

      get templates_path

      expect(response.body).to include('Admin waiver')
    end

    it "doesn't open other people's templates" do
      sign_in(editor)

      get template_path(admin_template)

      expect(response).to redirect_to(root_path)
    end

    it 'shows admins everything, or only their own with the Mine filter' do
      sign_in(admin)

      get templates_path
      expect(response.body).to include('Admin waiver', 'Erin form')

      get templates_path(owner: 'me')
      expect(response.body).to include('Admin waiver')
      expect(response.body).not_to include('Erin form')

      get templates_path
      expect(response.body).not_to include('Erin form')

      get templates_path(owner: 'all')
      expect(response.body).to include('Erin form')
    end

    it 'ignores the Mine filter for editors' do
      TemplateUserShare.create!(template: admin_template, user: editor, ability: TemplateUserShare::VIEW_ABILITY)
      sign_in(editor)

      get templates_path(owner: 'me')

      expect(response.body).to include('Admin waiver', 'Erin form')
    end
  end

  describe 'folders' do
    let(:folder) { create(:template_folder, account:, author: admin, name: 'HR forms') }

    before { admin_template.update!(folder:) }

    it "doesn't open folders with no visible templates for editors" do
      sign_in(editor)

      get folder_path(folder)

      expect(response).to redirect_to(root_path)
    end

    it 'opens the folder once a template in it is shared' do
      TemplateUserShare.create!(template: admin_template, user: editor, ability: TemplateUserShare::VIEW_ABILITY)
      sign_in(editor)

      get folder_path(folder)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Admin waiver')
    end

    it "doesn't let editors rename other people's folders" do
      TemplateUserShare.create!(template: admin_template, user: editor, ability: TemplateUserShare::EDIT_ABILITY)
      sign_in(editor)

      put folder_path(folder), params: { template_folder: { name: 'Renamed' } }

      expect(folder.reload.name).to eq('HR forms')
    end
  end

  describe 'sharing' do
    it 'lets the owner share with editors and viewers' do
      sign_in(editor)

      get template_user_shares_path(editor_template)
      expect(response.body).to include(other_editor.email, viewer.email)
      expect(response.body).not_to include(admin.email)

      put template_user_shares_path(editor_template), params: {
        shares: { other_editor.id => 'edit', viewer.id => 'edit' }
      }

      expect(TemplateUserShare.find_by(template: editor_template, user: other_editor).ability).to eq('edit')
      expect(TemplateUserShare.find_by(template: editor_template, user: viewer).ability).to eq('view')
    end

    it 'removes a share' do
      TemplateUserShare.create!(template: editor_template, user: viewer, ability: TemplateUserShare::VIEW_ABILITY)
      sign_in(editor)

      put template_user_shares_path(editor_template), params: { shares: { viewer.id => '' } }

      expect(TemplateUserShare.exists?(template: editor_template, user: viewer)).to be(false)
    end

    it "doesn't let others share a template" do
      TemplateUserShare.create!(template: editor_template, user: other_editor, ability: TemplateUserShare::EDIT_ABILITY)
      sign_in(other_editor)

      put template_user_shares_path(editor_template), params: { shares: { viewer.id => 'view' } }

      expect(response).to redirect_to(root_path)
      expect(TemplateUserShare.exists?(user: viewer)).to be(false)
    end

    it 'lets admins share any template' do
      sign_in(admin)

      put template_user_shares_path(editor_template), params: { shares: { viewer.id => 'view' } }

      expect(TemplateUserShare.exists?(template: editor_template, user: viewer)).to be(true)
    end

    it 'shows viewers only shared templates' do
      TemplateUserShare.create!(template: admin_template, user: viewer, ability: TemplateUserShare::VIEW_ABILITY)
      sign_in(viewer)

      get templates_path

      expect(response.body).to include('Admin waiver')
      expect(response.body).not_to include('Erin form')
    end
  end

  describe 'transferring templates' do
    it 'lets admins move all templates to another user' do
      TemplateUserShare.create!(template: editor_template, user: other_editor, ability: TemplateUserShare::VIEW_ABILITY)
      sign_in(admin)

      get edit_user_transfer_templates_path(editor)
      expect(response).to have_http_status(:ok)

      put user_transfer_templates_path(editor), params: { recipient_id: other_editor.id }

      expect(editor_template.reload.author).to eq(other_editor)
      expect(TemplateUserShare.exists?(template: editor_template, user: other_editor)).to be(false)
    end

    it "doesn't move templates to a viewer" do
      sign_in(admin)

      put user_transfer_templates_path(editor), params: { recipient_id: viewer.id }

      expect(editor_template.reload.author).to eq(editor)
    end

    it "doesn't let editors transfer templates" do
      sign_in(editor)

      put user_transfer_templates_path(editor), params: { recipient_id: other_editor.id }

      expect(response).to redirect_to(root_path)
      expect(editor_template.reload.author).to eq(editor)
    end
  end

  describe 'API' do
    it 'lists only templates the token owner can see' do
      get '/api/templates', headers: { 'x-auth-token': editor.access_token.token }

      expect(response.parsed_body['data'].pluck('name')).to eq(['Erin form'])
    end
  end
end
