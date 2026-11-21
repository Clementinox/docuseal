# frozen_string_literal: true

RSpec.describe Submissions::BuildListSubmissions do
  let(:account) { create(:account) }
  let(:user) { create(:user, account:) }

  context 'with a single party template' do
    let(:template) { create(:template, account:, author: user, only_field_types: %w[text]) }

    it 'builds submissions from contact columns and prefills fields by name' do
      rows = [
        { 'Email' => 'ann@example.com', 'Name' => 'Ann', 'First Name' => 'Ann' },
        { 'Email' => '', 'Name' => '', 'First Name' => '' }
      ]

      result = described_class.call(template, rows)

      expect(result.size).to eq(1)
      expect(result.first[:submitters].first).to include(
        'uuid' => template.submitters.first['uuid'],
        'email' => 'ann@example.com',
        'name' => 'Ann',
        'values' => { 'First Name' => 'Ann' }
      )
    end

    it 'builds example headers' do
      expect(described_class.example_headers(template).first(3)).to eq(%w[Email Name Phone])
    end
  end

  context 'with a multi party template' do
    let(:template) { create(:template, account:, author: user, submitter_count: 2, only_field_types: %w[text]) }

    it 'maps prefixed columns to each party' do
      rows = [
        {
          'First Party Email' => 'one@example.com',
          'First Party Name' => 'One',
          'Second Party Email' => 'two@example.com',
          'Second Party First Name' => 'Two'
        }
      ]

      submitters = described_class.call(template, rows).first[:submitters]

      expect(submitters.size).to eq(2)
      expect(submitters.first).to include('email' => 'one@example.com', 'name' => 'One')
      expect(submitters.second).to include('email' => 'two@example.com', 'values' => { 'First Name' => 'Two' })
    end
  end

  describe Submissions::ParseListFile do
    it 'parses semicolon separated CSV with BOM' do
      rows = described_class.parse_csv("﻿Email;Name\nann@example.com;Ann\n")

      expect(rows).to eq([{ 'Email' => 'ann@example.com', 'Name' => 'Ann' }])
    end

    it 'converts spreadsheet column references to indexes' do
      expect(described_class.column_index('A1')).to eq(0)
      expect(described_class.column_index('AB12')).to eq(27)
    end

    it 'rejects unsupported files' do
      file = Rack::Test::UploadedFile.new(Rails.root.join('spec/fixtures/sample-image.png'), 'image/png')

      expect { described_class.call(file) }.to raise_error(Submissions::ParseListFile::InvalidFile)
    end
  end
end
