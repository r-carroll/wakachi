# frozen_string_literal: true

# Differential test: generated sentences through mecab and Wakachi, compared
# byte for byte (surfaces, features, order).
#
# Usage: ruby [--yjit] script/fuzz.rb IMAGE ORACLE_DIR CORPUS [COUNT] [SEED]
#
# IMAGE must be compiled with --readdir and the oracle's --iconv, on the file
# system where the oracle was built, so equal-cost ties go the same way.
# COUNT is sentences per generator (default 5000). The same COUNT and SEED
# give the same input. Exits 1 if anything differs; prints each generator's
# count and the first differences, shortened by removing characters.
require "open3"
require_relative "../lib/wakachi"

image, oracle, corpus, count, seed = ARGV
abort "usage: ruby script/fuzz.rb IMAGE ORACLE_DIR CORPUS [COUNT] [SEED]" unless corpus
count = Integer(count || 5000)
seed = Integer(seed || 1)
rng = Random.new(seed)

dic = Wakachi::Dictionary.load(image)
tagger = Wakachi::Tagger.new(dic)
lines = File.readlines(corpus, chomp: true, encoding: "UTF-8")

range = ->(a, b) { (a..b).map { |c| [c].pack("U") } }
SCRIPTS = {
  hiragana: range.(0x3041, 0x3096), katakana: range.(0x30A1, 0x30FC), halfkana: range.(0xFF61, 0xFF9F),
  kanji: range.(0x4E00, 0x9FFF), numerals: "〇一二三四五六七八九十百千万億兆".chars, digits: [*"0".."9"],
  wide: range.(0xFF01, 0xFF5E), ascii: range.(0x21, 0x7E), greek: range.(0x391, 0x3C9), cyrillic: range.(0x410, 0x44F),
  space: [" ", " ", "  ", "\t", "\u3000", "\u00A0"], punct: "、。・「」『』（）！？…―—～〜ー々〆ヶ".chars,
  emoji: %W[😀 👍 👨‍👩‍👧 🇯🇵 ❤️ ☕ 𠮷 𩸽], hangul: range.(0xAC00, 0xAC80), marks: %W[\u3099 \u309A \u0301 \u200B \uFEFF \uFFFD \uFFFE \uFFFF]
}.freeze
# Any scalar value except NUL, LF and CR (the mecab CLI reads lines).
any = lambda do
  loop do
    c = rng.rand(4).zero? ? rng.rand(0x110000) : rng.rand(0x10000)
    return [c].pack("U") unless [0, 10, 13].include?(c) || (0xD800..0xDFFF).cover?(c)
  end
end
pick = ->(a) { a[rng.rand(a.size)] }
run_of = ->(k, n) { Array.new(1 + rng.rand(n)) { pick.(SCRIPTS[k]) }.join }
word = -> { dic.surface(rng.rand(dic.surfaces_count)) }

GENERATORS = {
  "script runs" => -> { Array.new(1 + rng.rand(12)) { run_of.(pick.(SCRIPTS.keys), 8) }.join },
  "dictionary words" => -> { Array.new(1 + rng.rand(12)) { word.() }.join },
  "words and runs" => -> { Array.new(1 + rng.rand(12)) { rng.rand(2).zero? ? word.() : run_of.(pick.(SCRIPTS.keys), 5) }.join },
  "corpus splices" => lambda {
    a = pick.(lines)
    b = pick.(lines)
    a[0, rng.rand(a.size + 1)] + b[rng.rand(b.size + 1)..]
  },
  "corpus edits" => lambda {
    s = pick.(lines).dup
    (1 + rng.rand(5)).times do
      i = rng.rand(s.size + 1)
      case rng.rand(3)
      when 0 then s.insert(i, run_of.(pick.(SCRIPTS.keys), 3))
      when 1 then s[i, 1 + rng.rand(3)] = "" if i < s.size
      else s.insert(i, " " * (1 + rng.rand(3)))
      end
    end
    s
  },
  # Around max-grouping-size (24), where unknown-word grouping switches off.
  "long runs" => -> { Array.new(1 + rng.rand(3)) { k = pick.(SCRIPTS.keys); Array.new(20 + rng.rand(12)) { pick.(SCRIPTS[k]) }.join }.join(pick.(["", " ", "の"])) },
  # Whole paragraphs on one line, to a few kB; 1/20 of COUNT, as they are slow.
  "long text" => -> { Array.new(20 + rng.rand(40)) { pick.(lines) }.join },
  "any code point" => -> { Array.new(1 + rng.rand(30)) { any.() }.join }
}.freeze

mecab = lambda do |sentences|
  out, status = Open3.capture2("mecab", "-b", "65536", "-d", oracle, stdin_data: sentences.map { "#{_1}\n" }.join, binmode: true)
  abort "mecab failed: #{status}" unless status.success?
  blocks = out.b.split(/^EOS\n/n, -1)
  blocks.pop
  abort "sentence count #{sentences.size} != EOS count #{blocks.size}" unless blocks.size == sentences.size
  blocks
end
ours = ->(s) { tagger.parse(s).b.delete_suffix("EOS\n".b) }
differs = ->(s) { !s.empty? && ours.(s) != mecab.([s])[0] }
shrink = lambda do |s|
  loop do
    smaller = s.size.times.lazy.map { |i| s[0, i] + s[i + 1..] }.find { differs.(_1) }
    return s unless smaller

    s = smaller
  end
end

total = bad = tokens = 0
puts "seed #{seed}, #{count} sentences per generator, #{RUBY_DESCRIPTION}"
per_generator = count
GENERATORS.each do |name, gen|
  count = name == "long text" ? per_generator.ceildiv(20) : per_generator
  sentences = Array.new(count) { gen.() }
  diffs = []
  sentences.zip(mecab.(sentences)) do |s, ref|
    tokens += ref.count("\n")
    diffs << s if ours.(s) != ref
  end
  total += count
  bad += diffs.size
  puts format("%-18s %d of %d identical", name, count - diffs.size, count)
  diffs.min_by(3, &:size).each do |s|
    t = shrink.(s)
    puts "  input #{t.dump}", "    mecab:   #{mecab.([t])[0].force_encoding("UTF-8").inspect}", "    wakachi: #{ours.(t).force_encoding("UTF-8").inspect}"
  end
end
puts "total: #{total - bad} of #{total} identical, #{tokens} MeCab tokens"
exit(bad.zero? ? 0 : 1)
