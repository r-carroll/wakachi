# frozen_string_literal: true

# Where Suika's segmentation differs from MeCab's on a corpus.
# For each sentence whose surface sequence differs, takes the surfaces only
# MeCab has plus those only Suika has, and classifies the joined text:
#   latin_digits_space  only Latin letters, digits and spaces
#   katakana            contains a katakana character
#   other               anything else
# Prints the counts, then up to SHOW examples.
#
# Usage: ruby bench/suika_diff.rb CORPUS REFERENCE.mecab [SHOW]
require "suika"

corpus, reference, show = ARGV
show = (show || 20).to_i
tagger = Suika::Tagger.new
sentences = File.readlines(corpus, chomp: true, encoding: "UTF-8")
expected = File.read(reference, encoding: "UTF-8").split("EOS\n").map do |block|
  block.lines.map { _1.split("\t", 2).first }
end

kinds = Hash.new(0)
examples = []
sentences.each_with_index do |s, i|
  got = tagger.parse(s).map { _1.split("\t", 2).first }
  next if got == expected[i]

  only_mecab = expected[i] - got
  only_suika = got - expected[i]
  joined = (only_mecab + only_suika).join
  kind = if joined.match?(/\A[\p{Latin}\d\s]+\z/) then :latin_digits_space
         elsif joined.match?(/\p{Katakana}/) then :katakana
         else :other
         end
  kinds[kind] += 1
  examples << "line #{i + 1} (#{kind}): mecab #{only_mecab.first(6).inspect}, suika #{only_suika.first(6).inspect}" if examples.size < show
end

puts "suika #{Gem.loaded_specs['suika'].version}, #{RUBY_DESCRIPTION}"
puts "sentences: #{sentences.size}, differing: #{kinds.values.sum}"
kinds.sort_by { -_2 }.each { |k, v| puts "#{k}: #{v}" }
puts
puts examples
