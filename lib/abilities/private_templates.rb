# frozen_string_literal: true

# Fork-only: who can see and edit which templates and submissions (see FORK_CHANGES.md).
#
# - Editors see templates they created plus templates shared with them, and submissions of those
#   templates plus submissions they sent themselves. They edit their own templates and templates
#   shared with them with "edit".
# - Viewers see only templates shared with them and the submissions of those templates.
# - Admins aren't limited here (see Ability#admin_abilities).
#
# Each check has an SQL scope (used for lists, search and the API) and a matching Ruby check
# (used for single records). Both must give the same answer.
module Abilities
  module PrivateTemplates
    module_function

    def readable_templates(user)
      templates = Template.arel_table
      shared_ids = shares(user).select(:template_id).arel

      condition =
        if editor?(user)
          templates[:author_id].eq(user.id).or(templates[:id].in(shared_ids))
        else
          templates[:id].in(shared_ids)
        end

      Template.where(account_id: user.account_id).where(condition)
    end

    def editable_templates(user)
      templates = Template.arel_table
      shared_ids = shares(user, TemplateUserShare::EDIT_ABILITY).select(:template_id).arel

      Template.where(account_id: user.account_id)
              .where(templates[:author_id].eq(user.id).or(templates[:id].in(shared_ids)))
    end

    def readable_submissions(user)
      submissions = Submission.arel_table
      condition = submissions[:template_id].in(readable_templates(user).select(:id).arel)
      condition = condition.or(submissions[:created_by_user_id].eq(user.id)) if editor?(user)

      Submission.where(account_id: user.account_id).where(condition)
    end

    def readable_submitters(user)
      Submitter.where(account_id: user.account_id, submission_id: readable_submissions(user).select(:id))
    end

    def read_template?(template, user)
      return false if template.nil? || template.account_id != user.account_id
      return true if editor?(user) && template.author_id == user.id

      shared?(template, user)
    end

    def edit_template?(template, user)
      return false if template.nil? || template.account_id != user.account_id
      return true if template.author_id == user.id

      shared?(template, user, TemplateUserShare::EDIT_ABILITY)
    end

    def read_submission?(submission, user)
      return false if submission.nil? || submission.account_id != user.account_id
      return true if editor?(user) && submission.created_by_user_id.present? &&
                     submission.created_by_user_id == user.id

      read_template?(submission.template, user)
    end

    def read_submitter?(submitter, user)
      return false if submitter.account_id.present? && submitter.account_id != user.account_id

      read_submission?(submitter.submission, user)
    end

    def shares(user, ability = nil)
      scope = TemplateUserShare.where(user_id: user.id)
      ability ? scope.where(ability:) : scope
    end

    def shared?(template, user, ability = nil)
      return false if template.new_record?

      shares(user, ability).exists?(template_id: template.id)
    end

    def editor?(user)
      user.role == User::EDITOR_ROLE
    end
  end
end
