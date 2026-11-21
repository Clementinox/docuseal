# frozen_string_literal: true

module Submitters
  module ScheduleReminder
    DURATION_KEYS = %w[first_duration second_duration third_duration].freeze

    DURATION_UNITS = {
      'hour' => :hours, 'hours' => :hours,
      'day' => :days, 'days' => :days
    }.freeze

    CHAIN_KEY = 'reminders_chain'

    module_function

    # Starts a new reminders chain after an invitation email has been sent.
    # Any previously scheduled reminders for the submitter are invalidated.
    def start(submitter)
      return if duration_for(submitter.account, 1).blank?

      submitter.preferences[CHAIN_KEY] = SecureRandom.uuid
      submitter.save!

      call(submitter, 1)
    end

    # Schedules reminder number `index` (1-based) if the account has it configured.
    def call(submitter, index)
      duration = duration_for(submitter.account, index)

      return if duration.blank?
      return if submitter.preferences[CHAIN_KEY].blank?

      SendSubmitterReminderEmailJob.perform_in(duration, 'submitter_id' => submitter.id,
                                                         'index' => index,
                                                         'chain' => submitter.preferences[CHAIN_KEY])
    end

    def duration_for(account, index)
      key = DURATION_KEYS[index - 1]

      return if key.blank?

      config = account.account_configs.find_by(key: AccountConfig::SUBMITTER_REMINDERS)

      return unless config&.value.is_a?(Hash)

      parse_duration(AccountConfigs::REMINDER_DURATIONS[config.value[key]])
    end

    def parse_duration(value)
      number, unit = value.to_s.split

      unit = DURATION_UNITS[unit]

      return if unit.blank? || number.to_i <= 0

      number.to_i.public_send(unit)
    end
  end
end
