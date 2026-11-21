# frozen_string_literal: true

RSpec.describe SendSubmitterReminderEmailJob do
  let(:account) { create(:account) }
  let(:user) { create(:user, account:) }
  let(:template) { create(:template, account:, author: user) }
  let(:submission) { create(:submission, :with_submitters, template:, created_by_user: user) }
  let(:submitter) { submission.submitters.first }
  let(:chain) { SecureRandom.uuid }

  before do
    create(:account_config, account:, key: AccountConfig::SUBMITTER_REMINDERS,
                            value: { 'first_duration' => 'two_days', 'second_duration' => 'four_days' })

    submitter.update!(sent_at: Time.current, preferences: submitter.preferences.merge('reminders_chain' => chain))

    allow(Accounts).to receive_messages(can_send_emails?: true, can_send_invitation_emails?: true)
    allow(described_class).to receive(:perform_in)
  end

  it 'sends a reminder email and schedules the next one' do
    expect do
      described_class.new.perform('submitter_id' => submitter.id, 'index' => 1, 'chain' => chain)
    end.to change(ActionMailer::Base.deliveries, :count).by(1)

    expect(SubmissionEvent.exists?(submitter:, event_type: 'send_reminder_email')).to be(true)
    expect(described_class).to have_received(:perform_in)
      .with(4.days, 'submitter_id' => submitter.id, 'index' => 2, 'chain' => chain)
  end

  it 'uses the reminder email template when configured' do
    create(:account_config, account:, key: AccountConfig::SUBMITTER_INVITATION_REMINDER_EMAIL_KEY,
                            value: { 'subject' => 'Friendly reminder: {template.name}', 'body' => 'Please sign' })

    described_class.new.perform('submitter_id' => submitter.id, 'index' => 1, 'chain' => chain)

    expect(ActionMailer::Base.deliveries.last.subject).to eq("Friendly reminder: #{template.name}")
  end

  it 'does not schedule more reminders than configured' do
    described_class.new.perform('submitter_id' => submitter.id, 'index' => 2, 'chain' => chain)

    expect(described_class).not_to have_received(:perform_in)
  end

  it 'skips completed submitters' do
    submitter.update!(completed_at: Time.current)

    expect do
      described_class.new.perform('submitter_id' => submitter.id, 'index' => 1, 'chain' => chain)
    end.not_to change(ActionMailer::Base.deliveries, :count)
  end

  it 'skips reminders from an outdated chain' do
    expect do
      described_class.new.perform('submitter_id' => submitter.id, 'index' => 1, 'chain' => SecureRandom.uuid)
    end.not_to change(ActionMailer::Base.deliveries, :count)
  end

  describe Submitters::ScheduleReminder do
    it 'parses reminder durations' do
      expect(described_class.parse_duration('24 hours')).to eq(24.hours)
      expect(described_class.parse_duration('7 days')).to eq(7.days)
      expect(described_class.parse_duration('1 week')).to be_nil
      expect(described_class.parse_duration(nil)).to be_nil
    end
  end
end
