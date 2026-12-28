# frozen_string_literal: true

# Wakachi: a MeCab-compatible Japanese morphological analyzer in pure Ruby.
# Stdlib only; no C extension, no FFI.
module Wakachi
  VERSION = "0.0.1"
end

require_relative "wakachi/char_table"
require_relative "wakachi/dictionary"
require_relative "wakachi/compiler"
require_relative "wakachi/tagger"
