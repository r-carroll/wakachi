# frozen_string_literal: true

require_relative "lib/wakachi"

Gem::Specification.new do |s|
  s.name = "wakachi"
  s.version = Wakachi::VERSION
  s.summary = "A MeCab-compatible Japanese morphological analyzer in pure Ruby"
  s.description = "Reads MeCab source dictionaries (IPADIC) and gives MeCab 0.996's output, " \
                  "using only the Ruby standard library: no C extension, no FFI."
  s.authors = ["Ryan Carroll"]
  s.license = "MIT"
  s.homepage = "https://github.com/r-carroll/wakachi"
  s.metadata = { "source_code_uri" => s.homepage, "rubygems_mfa_required" => "true" }
  s.required_ruby_version = ">= 3.3"
  s.files = Dir["lib/**/*.rb"] + ["exe/wakachi", "LICENSE", "README.md"]
  s.bindir = "exe"
  s.executables = ["wakachi"]
end
