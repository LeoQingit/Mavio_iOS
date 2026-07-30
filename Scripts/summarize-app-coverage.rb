#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "fileutils"
require "time"

options = {}
until ARGV.empty?
  option = ARGV.shift
  case option
  when "--input", "--output", "--text-output", "--repo-root", "--product-target"
    value = ARGV.shift
    abort "error: #{option} requires a value" unless value
    options[option] = value
  else
    abort "error: unknown option #{option}"
  end
end

input = options["--input"]
abort "error: --input requires a path" unless input
output = options["--output"]
text_output = options["--text-output"]
repo_root = options["--repo-root"]
abort "error: --output requires a path" unless output
abort "error: --text-output requires a path" unless text_output
abort "error: --repo-root requires a path" unless repo_root
abort "error: coverage report is empty" unless File.file?(input) && !File.read(input).strip.empty?

begin
  report = JSON.parse(File.read(input))
rescue JSON::ParserError => error
  abort "error: coverage report is malformed JSON: #{error.message}"
end

targets = report.is_a?(Hash) ? report["targets"] : report
abort "error: coverage report must contain a non-empty target array" unless targets.is_a?(Array) && !targets.empty?
product_target_name = options.fetch("--product-target", "Mavio.app")
product_targets = targets.select { |target| target.is_a?(Hash) && target["name"] == product_target_name }
if product_targets.empty?
  abort %(error: product coverage target "#{product_target_name}" was not found)
end
if product_targets.length > 1
  abort %(error: product coverage target "#{product_target_name}" appeared more than once)
end

product_target = product_targets.fetch(0)
files = product_target["files"]
abort "error: product coverage target contains no file evidence" unless files.is_a?(Array) && !files.empty?

repo_root = File.expand_path(repo_root)
product_source_root = File.join(repo_root, "Mavio")

included_files = []
excluded_file_count = 0
seen_paths = {}
files.each do |file|
  abort "error: product coverage file evidence must be an object" unless file.is_a?(Hash)
  raw_path = file["path"] || file["name"]
  abort "error: product coverage file evidence is missing path/name" unless raw_path.is_a?(String) && !raw_path.empty?

  absolute_path = File.expand_path(raw_path, repo_root)
  relative_path =
    if absolute_path.start_with?("#{repo_root}/")
      absolute_path.delete_prefix("#{repo_root}/")
    end
  generated = relative_path&.split("/")&.include?("Generated") ||
              relative_path&.split("/")&.include?("DerivedSources") ||
              File.basename(raw_path).match?(/(?:\.generated|\+Generated)\.swift\z/i)
  unless absolute_path.start_with?("#{product_source_root}/") && !generated
    excluded_file_count += 1
    next
  end

  abort "error: duplicate product source coverage path #{relative_path}" if seen_paths[relative_path]
  seen_paths[relative_path] = true

  covered_lines = file["coveredLines"]
  executable_lines = file["executableLines"]
  unless covered_lines.is_a?(Integer) && executable_lines.is_a?(Integer) &&
         covered_lines >= 0 && executable_lines >= 0 && covered_lines <= executable_lines
    abort "error: invalid line counters for product source #{relative_path}"
  end

  included_files << {
    "path" => relative_path,
    "coveredLines" => covered_lines,
    "executableLines" => executable_lines,
    "lineCoveragePercent" => executable_lines.zero? ? 0.0 : covered_lines.fdiv(executable_lines) * 100.0,
  }
end

abort "error: product coverage report contained no repository Mavio/ source files" if included_files.empty?

covered_lines = included_files.sum { |file| file.fetch("coveredLines") }
executable_lines = included_files.sum { |file| file.fetch("executableLines") }
abort "error: product coverage report contained zero executable repository source lines" if executable_lines.zero?

included_files.sort_by! { |file| file.fetch("path") }
coverage_percent = covered_lines.fdiv(executable_lines) * 100.0
source_rule = "Exact Mavio.app target; include only repository Mavio/ files; exclude test targets, sources outside Mavio/, Generated/ or DerivedSources/, and *.generated.swift or *+Generated.swift."
summary = {
  "schemaVersion" => 1,
  "generatedAt" => Time.now.utc.iso8601,
  "productTarget" => product_target_name,
  "sourceRule" => source_rule,
  "includedFileCount" => included_files.length,
  "excludedFileCount" => excluded_file_count,
  "excludedTargets" => targets.each_with_object([]) do |target, names|
    names << target["name"] if target.is_a?(Hash) && target["name"] != product_target_name
  end,
  "totals" => {
    "coveredLines" => covered_lines,
    "executableLines" => executable_lines,
    "lineCoveragePercent" => coverage_percent,
  },
  "files" => included_files,
}

FileUtils.mkdir_p(File.dirname(output))
FileUtils.mkdir_p(File.dirname(text_output))
File.write(output, "#{JSON.pretty_generate(summary)}\n")
File.write(
  text_output,
  format(
    "%s: %.2f%% (%d/%d)\nIncluded product source files: %d\nExcluded files: %d\nRule: %s\n",
    product_target_name,
    coverage_percent,
    covered_lines,
    executable_lines,
    included_files.length,
    excluded_file_count,
    source_rule
  )
)
puts format("%s: %.2f%% (%d/%d)", product_target_name, coverage_percent, covered_lines, executable_lines)
