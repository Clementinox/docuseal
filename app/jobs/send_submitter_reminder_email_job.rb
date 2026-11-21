# frozen_string_literal: true

class SendSubmitterReminderEmailJob
  include Sidekiq::Job

  sidekiq_options queue: :mailers

  def perform(params = {})
    submitter = Submitter.find_by(id: params['submitter_id'])

    return unless submitter
    return unless sendable?(submitter, params)

    mail = SubmitterMailer.invitation_email(submitter, reminder: true)

    Submitters::ValidateSending.call(submitter, mail)

    mail.deliver_now!

    SubmissionEvent.create!(submitter:, event_type: 'send_reminder_email')

    Submitters::ScheduleReminder.call(submitter, params['index'].to_i + 1)
  end

  private

  def sendable?(submitter, params)
    return false if submitter.preferences[Submitters::ScheduleReminder::CHAIN_KEY] != params['chain']
    return false if Submitters::ScheduleReminder.duration_for(submitter.account, params['index'].to_i).blank?
    return false if submitter.email.blank? || submitter.viewer?
    return false if submitter.completed_at? || submitter.declined_at?
    return false if submitter.submission.archived_at? || submitter.submission.expired?
    return false if submitter.submission.completed_at?
    return false if submitter.template&.archived_at?
    return false unless Accounts.can_send_emails?(submitter.account, on_events: true)

    Accounts.can_send_invitation_emails?(submitter.account)
  end
end
