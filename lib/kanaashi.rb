# frozen_string_literal: true

# Kanaashi: a MeCab-compatible Japanese morphological analyzer in pure Ruby.
# Stdlib only; no C extension, no FFI. Working name from the RubyKaigi 2027
# plan (docs/research/rubykaigi-2027-pure-ruby-japanese-tokenizer.md).
module Kanaashi
  VERSION = "0.0.1"
end

require_relative "kanaashi/char_table"
require_relative "kanaashi/dictionary"
require_relative "kanaashi/compiler"
require_relative "kanaashi/tagger"
