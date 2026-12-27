# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/kanaashi"

module KanaashiTest
  FIXTURES = File.expand_path("fixtures", __dir__)
  TOY_DIR = File.join(FIXTURES, "toy")

  def self.toy_dictionary
    @toy_dictionary ||= Kanaashi::Compiler.compile(TOY_DIR)
  end

  # Path to a compiled IPADIC image, from KANAASHI_IMAGE. Tests that need
  # the real dictionary skip when it is not set (the dictionary is not
  # vendored; see README and script/fetch_ipadic.sh).
  def self.ipadic_image
    path = ENV["KANAASHI_IMAGE"]
    path if path && File.exist?(path)
  end
end
