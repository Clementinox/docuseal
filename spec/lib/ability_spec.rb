# frozen_string_literal: true

RSpec.describe Ability do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account:) }
  let(:template) { create(:template, account:, author: admin, attachment_count: 0) }
  let(:submission) { create(:submission, :with_submitters, template:, created_by_user: admin) }
  let(:other_user) { create(:user, account:) }
  let(:account_config) { AccountConfig.new(account:, key: AccountConfig::ALLOW_TO_DECLINE_KEY) }

  context 'with an admin' do
    subject(:ability) { described_class.new(admin) }

    it 'manages account settings, users and templates' do
      expect(ability.can?(:manage, account_config)).to be(true)
      expect(ability.can?(:manage, other_user)).to be(true)
      expect(ability.can?(:update, template)).to be(true)
      expect(ability.can?(:destroy, template)).to be(true)
      expect(ability.can?(:manage, :bulk_send)).to be(true)
      expect(ability.can?(:manage, :custom_logo)).to be(true)
    end

    it "sees, shares and transfers everyone's templates" do
      editor = create(:user, account:, role: User::EDITOR_ROLE)
      editor_template = create(:template, account:, author: editor, attachment_count: 0)

      expect(ability.can?(:read, editor_template)).to be(true)
      expect(ability.can?(:update, editor_template)).to be(true)
      expect(ability.can?(:share, editor_template)).to be(true)
      expect(ability.can?(:transfer_templates, editor)).to be(true)
      expect(ability.can?(:manage, :templates_owner_filter)).to be(true)
    end
  end

  context 'with an unknown role' do
    subject(:ability) { described_class.new(User.new(account:, role: 'unknown')) }

    it 'has no permissions' do
      expect(ability.can?(:read, template)).to be(false)
      expect(ability.can?(:manage, account_config)).to be(false)
    end
  end

  context 'with an integration user' do
    subject(:ability) { described_class.new(create(:user, account:, role: User::INTEGRATION_ROLE)) }

    it 'keeps the same permissions as an admin' do
      expect(ability.can?(:update, template)).to be(true)
    end
  end

  context 'with an editor' do
    subject(:ability) { described_class.new(editor) }

    let(:editor) { create(:user, account:, role: User::EDITOR_ROLE) }
    let(:own_template) { create(:template, account:, author: editor, attachment_count: 0) }

    it 'creates templates and sends own templates' do
      expect(ability.can?(:create, Template.new(account:))).to be(true)
      expect(ability.can?(:update, own_template)).to be(true)
      expect(ability.can?(:create, Submission.new(account:))).to be(true)
      expect(ability.can?(:create, Submission.new(template: own_template, account_id: account.id))).to be(true)
      expect(ability.can?(:manage, :bulk_send)).to be(true)
    end

    it "doesn't see other people's templates or their submissions" do
      expect(ability.can?(:read, template)).to be(false)
      expect(ability.can?(:update, template)).to be(false)
      expect(ability.can?(:read, submission)).to be(false)
      expect(ability.can?(:read, submission.submitters.first)).to be(false)
      expect(Template.accessible_by(ability)).to be_empty
      expect(Submission.accessible_by(ability)).to be_empty
    end

    it 'sees submissions of own templates and submissions they sent' do
      own_template_submission = create(:submission, :with_submitters, template: own_template, created_by_user: admin)
      sent_submission = create(:submission, :with_submitters, template:, created_by_user: editor)

      expect(ability.can?(:read, own_template_submission)).to be(true)
      expect(ability.can?(:read, sent_submission)).to be(true)
      expect(Submission.accessible_by(ability)).to contain_exactly(own_template_submission, sent_submission)
      expect(Submitter.accessible_by(ability)).to match_array(
        own_template_submission.submitters + sent_submission.submitters
      )
    end

    it 'can view and send a template shared with "view"' do
      TemplateUserShare.create!(template:, user: editor, ability: TemplateUserShare::VIEW_ABILITY)

      expect(ability.can?(:read, template)).to be(true)
      expect(ability.can?(:read, submission)).to be(true)
      expect(ability.can?(:create, Submission.new(template:, account_id: account.id))).to be(true)
      expect(ability.can?(:update, template)).to be(false)
      expect(ability.can?(:destroy, template)).to be(false)
      expect(ability.can?(:share, template)).to be(false)
      expect(Template.accessible_by(ability)).to contain_exactly(template)
      expect(Submission.accessible_by(ability)).to contain_exactly(submission)
    end

    it 'can edit a template shared with "edit"' do
      TemplateUserShare.create!(template:, user: editor, ability: TemplateUserShare::EDIT_ABILITY)

      expect(ability.can?(:read, template)).to be(true)
      expect(ability.can?(:update, template)).to be(true)
      expect(ability.can?(:destroy, template)).to be(false)
      expect(ability.can?(:share, template)).to be(false)
    end

    it 'shares only own templates' do
      expect(ability.can?(:share, own_template)).to be(true)
      expect(ability.can?(:share, template)).to be(false)
    end

    it 'only deletes own submissions' do
      own_submission = create(:submission, template: own_template, created_by_user: editor)
      other_submission = create(:submission, template: own_template, created_by_user: admin)

      expect(ability.can?(:destroy, own_submission)).to be(true)
      expect(ability.can?(:destroy, other_submission)).to be(false)
      expect(ability.can?(:update, other_submission)).to be(true)
    end

    it 'only deletes own templates' do
      TemplateUserShare.create!(template:, user: editor, ability: TemplateUserShare::EDIT_ABILITY)

      expect(ability.can?(:destroy, own_template)).to be(true)
      expect(ability.can?(:destroy, template)).to be(false)
    end

    it 'cannot manage users or account settings' do
      expect(ability.can?(:manage, other_user)).to be(false)
      expect(ability.can?(:create, account.users.new)).to be(false)
      expect(ability.can?(:manage, account_config)).to be(false)
      expect(ability.can?(:update, account)).to be(false)
      expect(ability.can?(:read, EncryptedConfig.new(account:))).to be(false)
      expect(ability.can?(:read, WebhookUrl.new(account:))).to be(false)
      expect(ability.can?(:transfer_templates, editor)).to be(false)
      expect(ability.can?(:manage, :templates_owner_filter)).to be(false)
    end

    it 'manages own profile' do
      expect(ability.can?(:manage, editor)).to be(true)
    end

    it 'renames only folders they created' do
      own_folder = create(:template_folder, account:, author: editor)
      other_folder = create(:template_folder, account:, author: admin)

      expect(ability.can?(:update, own_folder)).to be(true)
      expect(ability.can?(:update, other_folder)).to be(false)
      expect(ability.can?(:create, TemplateFolder.new(account:))).to be(true)
    end

    it 'cannot see shared templates from another account' do
      other_author = create(:user, account: other_account)
      other_template = create(:template, account: other_account, author: other_author, attachment_count: 0)
      TemplateUserShare.create!(template: other_template, user: editor, ability: TemplateUserShare::EDIT_ABILITY)

      expect(ability.can?(:read, other_template)).to be(false)
      expect(Template.accessible_by(ability)).to be_empty
    end
  end

  context 'with a viewer' do
    subject(:ability) { described_class.new(viewer) }

    let(:viewer) { create(:user, account:, role: User::VIEWER_ROLE) }

    it 'sees nothing until something is shared' do
      expect(ability.can?(:read, template)).to be(false)
      expect(ability.can?(:read, submission)).to be(false)
      expect(Template.accessible_by(ability)).to be_empty
      expect(Submission.accessible_by(ability)).to be_empty
    end

    it 'reads shared templates and their submissions' do
      TemplateUserShare.create!(template:, user: viewer, ability: TemplateUserShare::VIEW_ABILITY)

      expect(ability.can?(:read, template)).to be(true)
      expect(ability.can?(:read, submission)).to be(true)
      expect(ability.can?(:read, submission.submitters.first)).to be(true)
      expect(Template.accessible_by(ability)).to contain_exactly(template)
    end

    it 'cannot change templates or submissions, even with an "edit" share' do
      TemplateUserShare.create!(template:, user: viewer, ability: TemplateUserShare::EDIT_ABILITY)

      expect(ability.can?(:create, Template.new(account:))).to be(false)
      expect(ability.can?(:update, template)).to be(false)
      expect(ability.can?(:destroy, template)).to be(false)
      expect(ability.can?(:share, template)).to be(false)
      expect(ability.can?(:create, Submission.new(account:))).to be(false)
      expect(ability.can?(:destroy, submission)).to be(false)
      expect(ability.can?(:manage, :bulk_send)).to be(false)
    end

    it 'cannot sign templates themselves' do
      TemplateUserShare.create!(template:, user: viewer, ability: TemplateUserShare::VIEW_ABILITY)

      expect(ability.can?(:create, Submission.new(template:, account_id: account.id))).to be(false)
    end

    it 'cannot access other accounts' do
      other_author = create(:user, account: other_account)
      other_template = create(:template, account: other_account, author: other_author, attachment_count: 0)

      expect(ability.can?(:read, other_template)).to be(false)
    end
  end
end
