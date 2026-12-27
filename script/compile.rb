# frozen_string_literal: true

# Usage: ruby script/compile.rb SOURCE_DIR OUT_IMAGE [--readdir] [--iconv=glibc|macos]
#   --readdir      take CSV files in readdir() order, as mecab-dict-index does
#   --iconv=macos  map EUC-JP A1 BD the way macOS iconv does (Homebrew MeCab);
#                  the default, glibc, matches MeCab on Linux
require_relative "../lib/kanaashi"

src, out, *opts = ARGV
abort "usage: ruby script/compile.rb SOURCE_DIR OUT_IMAGE [--readdir] [--iconv=glibc|macos]" unless src && out

order = opts.include?("--readdir") ? :readdir : :sorted
t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
iconv = opts.find { _1.start_with?("--iconv=") }&.delete_prefix("--iconv=")&.to_sym || :glibc
dic = Kanaashi::Compiler.compile(src, file_order: order, iconv: iconv, log: $stdout)
dic.save(out)
el = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
puts "lexicon tokens: #{dic.lex_tokens}"
puts "distinct surfaces: #{dic.surfaces_count}"
puts "unknown templates: #{dic.tok_left.size - dic.lex_tokens}"
puts "matrix: #{dic.lsize}x#{dic.rsize}"
puts "image: #{out} #{File.size(out)} bytes"
puts "compile + save: #{el.round(2)} s"
