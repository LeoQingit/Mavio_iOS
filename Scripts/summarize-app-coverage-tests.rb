#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "tmpdir"

class SummarizeAppCoverageTests < Minitest::Test
  SUMMARIZER = File.expand_path("summarize-app-coverage.rb", __dir__)
  FIXTURES = File.expand_path("test-fixtures/app-coverage", __dir__)

  def test_empty_report_fails_closed
    _stdout, stderr, status = run_fixture("empty.json")

    refute status.success?
    assert_includes stderr, "coverage report is empty"
  end

  def test_malformed_report_fails_closed
    _stdout, stderr, status = run_fixture("malformed.json")

    refute status.success?
    assert_includes stderr, "coverage report is malformed JSON"
  end

  def test_report_with_only_test_target_fails_closed
    _stdout, stderr, status = run_fixture("only-test-target.json")

    refute status.success?
    assert_includes stderr, 'product coverage target "Mavio.app" was not found'
  end

  def test_product_summary_uses_only_repository_product_sources
    stdout, stderr, status, summary, text = run_fixture("product-and-inflated-tests.json")

    assert status.success?, "#{stdout}\n#{stderr}"
    assert_equal "Mavio.app", summary.fetch("productTarget")
    assert_equal 2, summary.fetch("includedFileCount")
    assert_equal 40, summary.dig("totals", "coveredLines")
    assert_equal 80, summary.dig("totals", "executableLines")
    assert_in_delta 50.0, summary.dig("totals", "lineCoveragePercent"), 0.0001
    assert_equal(
      ["Mavio/App/AppRoot.swift", "Mavio/Features/Home/HomeView.swift"],
      summary.fetch("files").map { |file| file.fetch("path") }
    )
    assert_includes summary.fetch("sourceRule"), "Mavio/"
    assert_includes text, "Mavio.app: 50.00% (40/80)"
  end

  def test_zero_executable_product_lines_fail_closed
    _stdout, stderr, status = run_fixture("zero-product-lines.json")

    refute status.success?
    assert_includes stderr, "zero executable repository source lines"
  end

  private

  def run_fixture(name)
    Dir.mktmpdir("mavio-coverage-summary") do |directory|
      output = File.join(directory, "summary.json")
      text = File.join(directory, "summary.txt")
      stdout, stderr, status = Open3.capture3(
        "/usr/bin/ruby",
        SUMMARIZER,
        "--input",
        File.join(FIXTURES, name),
        "--output",
        output,
        "--text-output",
        text,
        "--repo-root",
        "/repo"
      )
      summary = JSON.parse(File.read(output)) if File.file?(output)
      text = File.read(text) if File.file?(text)
      return stdout, stderr, status, summary, text
    end
  end
end
