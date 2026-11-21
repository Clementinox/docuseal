# frozen_string_literal: true

module Submissions
  # Reads a CSV or XLSX recipients list into an array of rows ({ 'Header' => 'value' }).
  module ParseListFile
    MAX_ROWS = 1000
    MAX_FILE_SIZE = 10.megabytes
    MAX_XLSX_ENTRY_SIZE = 50.megabytes

    XLSX_EXTENSION = '.xlsx'
    CSV_EXTENSIONS = %w[.csv .txt .tsv].freeze

    BaseError = Class.new(StandardError)
    InvalidFile = Class.new(BaseError)
    TooManyRows = Class.new(BaseError)

    module_function

    def call(file)
      raise InvalidFile, 'File is missing' if file.blank?
      raise InvalidFile, 'File is too large' if file.size > MAX_FILE_SIZE

      extension = File.extname(file.original_filename.to_s).downcase

      rows =
        if extension == XLSX_EXTENSION
          parse_xlsx(file.path)
        elsif CSV_EXTENSIONS.include?(extension)
          parse_csv(File.read(file.path, mode: 'rb'))
        else
          raise InvalidFile, 'Upload a .csv or .xlsx file'
        end

      rows = rows.reject { |row| row.values.all?(&:blank?) }

      raise InvalidFile, 'The file has no rows' if rows.empty?
      raise TooManyRows, "The file has more than #{MAX_ROWS} rows" if rows.size > MAX_ROWS

      rows
    end

    def parse_csv(content)
      require 'csv'

      content = content.dup.force_encoding(Encoding::UTF_8)
      content = content.encode(Encoding::UTF_8, Encoding::ISO_8859_1) unless content.valid_encoding?
      content = content.delete_prefix("﻿")

      col_sep = detect_col_sep(content.lines.first.to_s)

      CSV.parse(content, headers: true, col_sep:).map do |row|
        row.to_h.each_with_object({}) do |(key, value), acc|
          next if key.blank?

          acc[key.to_s.strip] = value.to_s.strip
        end
      end
    rescue CSV::MalformedCSVError => e
      raise InvalidFile, "Invalid CSV file: #{e.message}"
    end

    def detect_col_sep(header_line)
      [',', ';', "\t"].max_by { |sep| header_line.count(sep) }
    end

    def parse_xlsx(path)
      require 'zip'

      Zip::File.open(path) do |zip|
        shared_strings = read_shared_strings(zip)
        sheet_xml = read_entry(zip, first_sheet_path(zip))

        raise InvalidFile, 'The spreadsheet has no sheets' if sheet_xml.blank?

        rows_to_hashes(read_sheet_rows(sheet_xml, shared_strings))
      end
    rescue Zip::Error
      raise InvalidFile, 'Invalid XLSX file'
    end

    def read_entry(zip, name)
      entry = name && zip.find_entry(name)

      return if entry.nil?
      raise InvalidFile, 'The spreadsheet is too large' if entry.size > MAX_XLSX_ENTRY_SIZE

      entry.get_input_stream.read
    end

    def first_sheet_path(zip)
      workbook = read_entry(zip, 'xl/workbook.xml')
      rels = read_entry(zip, 'xl/_rels/workbook.xml.rels')

      return 'xl/worksheets/sheet1.xml' if workbook.blank? || rels.blank?

      sheet_rel_id = Nokogiri::XML(workbook).remove_namespaces!.at_xpath('//sheets/sheet')&.[]('id')
      relationship = Nokogiri::XML(rels).remove_namespaces!.xpath('//Relationship').find do |node|
        node['Id'] == sheet_rel_id
      end
      target = relationship&.[]('Target')

      return 'xl/worksheets/sheet1.xml' if target.blank?

      target.start_with?('/') ? target.delete_prefix('/') : "xl/#{target}"
    end

    def read_shared_strings(zip)
      xml = read_entry(zip, 'xl/sharedStrings.xml')

      return [] if xml.blank?

      Nokogiri::XML(xml).remove_namespaces!.xpath('//si').map do |si|
        si.xpath('.//t').map(&:text).join
      end
    end

    def read_sheet_rows(sheet_xml, shared_strings)
      Nokogiri::XML(sheet_xml).remove_namespaces!.xpath('//sheetData/row').map do |row|
        row.xpath('c').each_with_object({}) do |cell, acc|
          acc[column_index(cell['r'])] = cell_value(cell, shared_strings)
        end
      end
    end

    def cell_value(cell, shared_strings)
      case cell['t']
      when 's'
        shared_strings[cell.at_xpath('v')&.text.to_i].to_s
      when 'inlineStr'
        cell.xpath('.//t').map(&:text).join
      when 'b'
        cell.at_xpath('v')&.text == '1' ? 'TRUE' : 'FALSE'
      else
        value = cell.at_xpath('v')&.text.to_s
        value.match?(/\A-?\d+\.0+\z/) ? value.to_i.to_s : value
      end
    end

    def column_index(ref)
      letters = ref.to_s[/\A[A-Z]+/]

      return 0 if letters.blank?

      letters.each_char.reduce(0) { |acc, char| (acc * 26) + (char.ord - 64) } - 1
    end

    def rows_to_hashes(rows)
      header_row = rows.shift || {}

      headers = header_row.transform_values { |value| value.to_s.strip }.compact_blank

      rows.map do |row|
        headers.each_with_object({}) do |(index, header), acc|
          acc[header] = row[index].to_s.strip
        end
      end
    end
  end
end
