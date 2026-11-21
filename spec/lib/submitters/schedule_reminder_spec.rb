# frozen_string_literal: true

RSpec.describe Submitters::ScheduleReminder do
  it 'parses reminder durations' do
    expect(described_class.parse_duration('24 hours')).to eq(24.hours)
    expect(described_class.parse_duration('7 days')).to eq(7.days)
    expect(described_class.parse_duration('1 week')).to be_nil
    expect(described_class.parse_duration(nil)).to be_nil
  end
end
