# frozen_string_literal: true

RSpec.describe Ability do
  let(:account) { create(:account) }
  let(:other_account) { create(:account) }
  let(:admin) { create(:user, account:) }
  let(:template) { create(:template, account:, author: admin, attachment_count: 0) }
  let(:submission) { create(:submission, template:, created_by_user: admin) }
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

    it 'creates and sends templates' do
      expect(ability.can?(:create, Template.new(account:))).to be(true)
      expect(ability.can?(:update, template)).to be(true)
      expect(ability.can?(:create, Submission.new(account:))).to be(true)
      expect(ability.can?(:manage, :bulk_send)).to be(true)
    end

    it 'only deletes own submissions' do
      own_submission = create(:submission, template:, created_by_user: editor)

      expect(ability.can?(:destroy, own_submission)).to be(true)
      expect(ability.can?(:destroy, submission)).to be(false)
      expect(ability.can?(:update, submission)).to be(true)
    end

    it 'only deletes own templates' do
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
    end

    it 'manages own profile' do
      expect(ability.can?(:manage, editor)).to be(true)
    end
  end

  context 'with a viewer' do
    subject(:ability) { described_class.new(viewer) }

    let(:viewer) { create(:user, account:, role: User::VIEWER_ROLE) }

    it 'reads templates and submissions' do
      expect(ability.can?(:read, template)).to be(true)
      expect(ability.can?(:read, submission)).to be(true)
    end

    it 'cannot change templates or submissions' do
      expect(ability.can?(:create, Template.new(account:))).to be(false)
      expect(ability.can?(:update, template)).to be(false)
      expect(ability.can?(:destroy, template)).to be(false)
      expect(ability.can?(:create, Submission.new(account:))).to be(false)
      expect(ability.can?(:destroy, submission)).to be(false)
      expect(ability.can?(:manage, :bulk_send)).to be(false)
    end

    it 'cannot sign templates themselves' do
      expect(ability.can?(:create, Submission.new(template:, account_id: account.id))).to be(false)
    end

    it 'cannot access other accounts' do
      other_author = create(:user, account: other_account)
      other_template = create(:template, account: other_account, author: other_author, attachment_count: 0)

      expect(ability.can?(:read, other_template)).to be(false)
    end
  end
end
