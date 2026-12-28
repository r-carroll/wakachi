# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/wakachi"

module WakachiTest
  FIXTURES = File.expand_path("fixtures", __dir__)
  TOY_DIR = File.join(FIXTURES, "toy")

  def self.toy_dictionary
    @toy_dictionary ||= Wakachi::Compiler.compile(TOY_DIR)
  end

  # Path to a compiled IPADIC image, from WAKACHI_IMAGE. Tests that need
  # the real dictionary skip when it is not set (the dictionary is not
  # vendored; see README and script/fetch_ipadic.sh).
  def self.ipadic_image
    path = ENV["WAKACHI_IMAGE"]
    path if path && File.exist?(path)
  end
end
