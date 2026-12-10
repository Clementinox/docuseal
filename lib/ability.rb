# frozen_string_literal: true

class Ability
  include CanCan::Ability

  def initialize(user)
    case user.role
    when User::ADMIN_ROLE, User::INTEGRATION_ROLE
      admin_abilities(user)
    when User::EDITOR_ROLE
      editor_abilities(user)
    when User::VIEWER_ROLE
      viewer_abilities(user)
    end
  end

  private

  def admin_abilities(user)
    can %i[read create update], Template, Abilities::TemplateConditions.collection(user) do |template|
      Abilities::TemplateConditions.entity(template, user:, ability: 'manage')
    end

    can :destroy, Template, account_id: user.account_id
    can :share, Template, account_id: user.account_id
    can :manage, :templates_owner_filter
    can :manage, TemplateFolder, account_id: user.account_id
    can :manage, TemplateSharing, template: { account_id: user.account_id }
    can :manage, Submission, account_id: user.account_id
    can :manage, Submitter, account_id: user.account_id
    can :manage, User, account_id: user.account_id
    can :manage, EncryptedConfig, account_id: user.account_id
    can :manage, EncryptedUserConfig, user_id: user.id
    can :manage, AccountConfig, account_id: user.account_id
    can :manage, UserConfig, user_id: user.id
    can :manage, Account, id: user.account_id
    can :manage, AccessToken, user_id: user.id
    can :manage, McpToken, user_id: user.id
    can :manage, WebhookUrl, account_id: user.account_id

    can :manage, :mcp

    feature_abilities
  end

  # Editors create and send templates and manage submissions, but can't manage
  # users, account settings, storage, e-signature certificates or webhooks.
  # They only see their own templates and templates shared with them (lib/abilities/private_templates.rb).
  def editor_abilities(user)
    can :read, Template, Abilities::PrivateTemplates.readable_templates(user) do |template|
      Abilities::PrivateTemplates.read_template?(template, user)
    end

    can :update, Template, Abilities::PrivateTemplates.editable_templates(user) do |template|
      Abilities::PrivateTemplates.edit_template?(template, user)
    end

    can :create, Template, account_id: user.account_id
    can :destroy, Template, account_id: user.account_id, author_id: user.id
    can :share, Template, account_id: user.account_id, author_id: user.id
    can %i[read create], TemplateFolder, account_id: user.account_id
    can %i[update destroy], TemplateFolder, account_id: user.account_id, author_id: user.id
    can :manage, TemplateSharing, template: { account_id: user.account_id, author_id: user.id }

    can :manage, Submission, Abilities::PrivateTemplates.readable_submissions(user) do |submission|
      Abilities::PrivateTemplates.read_submission?(submission, user)
    end

    can :create, Submission, account_id: user.account_id
    cannot :destroy, Submission
    can :destroy, Submission, account_id: user.account_id, created_by_user_id: user.id

    can :manage, Submitter, Abilities::PrivateTemplates.readable_submitters(user) do |submitter|
      Abilities::PrivateTemplates.read_submitter?(submitter, user)
    end

    can :create, Submitter, account_id: user.account_id
    can :read, Account, id: user.account_id

    personal_abilities(user)

    can :manage, :mcp

    feature_abilities
  end

  # Viewers can browse templates and submissions shared with them and download documents only.
  def viewer_abilities(user)
    can :read, Template, Abilities::PrivateTemplates.readable_templates(user) do |template|
      Abilities::PrivateTemplates.read_template?(template, user)
    end

    can :read, TemplateFolder, account_id: user.account_id

    can :read, Submission, Abilities::PrivateTemplates.readable_submissions(user) do |submission|
      Abilities::PrivateTemplates.read_submission?(submission, user)
    end

    can :read, Submitter, Abilities::PrivateTemplates.readable_submitters(user) do |submitter|
      Abilities::PrivateTemplates.read_submitter?(submitter, user)
    end

    can :read, Account, id: user.account_id

    personal_abilities(user)
  end

  def personal_abilities(user)
    can :manage, User, id: user.id
    can :manage, EncryptedUserConfig, user_id: user.id
    can :manage, UserConfig, user_id: user.id
    can :manage, AccessToken, user_id: user.id
    can :manage, McpToken, user_id: user.id
    cannot :transfer_templates, User
  end

  def feature_abilities
    can :manage, :reply_to
    can :manage, :personalization_advanced
    can :manage, :custom_logo
    can :manage, :email_reminders
    can :manage, :bulk_send
  end
end
