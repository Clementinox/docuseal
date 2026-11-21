# frozen_string_literal: true

module Submissions
  # Turns rows from an uploaded recipients list into submissions params.
  #
  # Single-party templates use columns "Email", "Name", "Phone"; any other column
  # is used to prefill the field with the same name.
  # Multi-party templates prefix each column with the party name, e.g.
  # "Client Email", "Client Name", "Client Phone", "Client Address".
  module BuildListSubmissions
    CONTACT_COLUMNS = {
      'email' => %w[email e-mail],
      'name' => %w[name full\ name],
      'phone' => %w[phone phone\ number mobile]
    }.freeze

    module_function

    def call(template, rows)
      submitters = list_submitters(template)

      rows.filter_map do |row|
        row = normalize_row(row)

        submitters_attrs = submitters.filter_map.with_index do |submitter, index|
          build_submitter_attrs(submitter, row, prefix: submitters.size > 1 ? normalize_key(submitter['name']) : nil,
                                               first: index.zero?)
        end

        next if submitters_attrs.empty?

        ActiveSupport::HashWithIndifferentAccess.new(submitters: submitters_attrs)
      end
    end

    def list_submitters(template)
      template.submitters.reject do |e|
        e['invite_by_uuid'].present? || e['optional_invite_by_uuid'].present? || e['invite_via_field_uuid'].present?
      end
    end

    def example_headers(template)
      submitters = list_submitters(template)
      fields = template.fields.to_a

      submitters.flat_map do |submitter|
        prefix = submitters.size > 1 ? "#{submitter['name']} " : ''

        field_names = fields.select { |f| f['submitter_uuid'] == submitter['uuid'] && f['prefillable'] }
                            .filter_map { |f| f['name'].presence }

        ["#{prefix}Email", "#{prefix}Name", "#{prefix}Phone", *field_names.map { |name| "#{prefix}#{name}" }]
      end
    end

    def example_csv(template)
      require 'csv'

      CSV.generate_line(example_headers(template))
    end

    def build_submitter_attrs(submitter, row, prefix:, first:)
      scoped = scoped_row(row, prefix)

      attrs = CONTACT_COLUMNS.each_with_object({}) do |(attr, names), acc|
        value = names.lazy.filter_map { |name| scoped[name].presence }.first
        value ||= names.lazy.filter_map { |name| row[name].presence }.first if prefix && first

        acc[attr] = value if value.present?
      end

      return if attrs.blank?

      contact_keys = CONTACT_COLUMNS.values.flatten

      values = scoped.except(*contact_keys).compact_blank.transform_keys { |key| original_name(row, prefix, key) }

      ActiveSupport::HashWithIndifferentAccess.new({ 'uuid' => submitter['uuid'], 'values' => values }.merge(attrs))
    end

    def scoped_row(row, prefix)
      return row.except(:original) if prefix.blank?

      row.except(:original).each_with_object({}) do |(key, value), acc|
        acc[key.delete_prefix("#{prefix} ")] = value if key.start_with?("#{prefix} ")
      end
    end

    def original_name(row, prefix, key)
      full_key = prefix.present? ? "#{prefix} #{key}" : key
      original = row[:original][full_key]

      prefix.present? ? original.to_s.split(/\s+/, prefix.split(/\s+/).size + 1).last : original
    end

    def normalize_row(row)
      normalized = row.each_with_object({}) { |(key, value), acc| acc[normalize_key(key)] = value.to_s.strip }

      normalized[:original] = row.keys.index_by { |key| normalize_key(key) }.transform_values(&:to_s)

      normalized
    end

    def normalize_key(key)
      key.to_s.strip.squeeze(' ').downcase
    end
  end
end
