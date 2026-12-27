# frozen_string_literal: true

# Compares Kanaashi with MeCab output, sentence by sentence.
#
# Usage: ruby script/agree.rb IMAGE SENTENCES MECAB_OUTPUT [--show N]
#
# SENTENCES has one sentence per line. MECAB_OUTPUT is `mecab -d DIC < SENTENCES`
# (default output format): "surface\tfeature" lines, one "EOS" per sentence.
# Prints exact-match counts and segmentation F1 over token boundaries
# (byte offsets), plus POS (first 4 fields), base form and reading agreement
# over tokens whose span matches.
require_relative "../lib/kanaashi"

image, sent_path, mecab_path, *opts = ARGV
show = (i = opts.index("--show")) ? Integer(opts[i + 1]) : 5

sentences = File.readlines(sent_path, chomp: true, encoding: "UTF-8")
blocks = File.read(mecab_path, encoding: "UTF-8").split(/^EOS\n/, -1)
blocks.pop if blocks.last&.empty?
abort "sentence count #{sentences.size} != EOS count #{blocks.size}" unless sentences.size == blocks.size

tagger = Kanaashi::Tagger.new(Kanaashi::Dictionary.load(image))

# MeCab's output drops the skipped leading spaces from each surface, so spans
# are rebuilt by searching for each surface from the previous end.
def spans(sentence, tokens)
  pos = 0
  tokens.map do |surface, feature|
    b = sentence.b.index(surface.b, pos) or raise "surface #{surface.inspect} not found in #{sentence.inspect}"
    pos = b + surface.bytesize
    [b, pos, feature]
  end
end

exact_surface = 0
exact_feature = 0
tp = fp = fn = 0
aligned = pos_ok = base_ok = read_ok = 0
diffs = []

sentences.each_with_index do |s, i|
  ref = blocks[i].lines(chomp: true).map { |l| l.split("\t", 2) }
  got = tagger.tokenize(s).map { |n| [n.surface, n.feature] }
  exact_surface += 1 if ref.map(&:first) == got.map(&:first)
  if ref == got
    exact_feature += 1
  else
    diffs << [i, s, ref, got]
  end

  rs = spans(s, ref)
  gs = spans(s, got)
  rb = rs.map { |b, e, _| [b, e] }
  gb = gs.map { |b, e, _| [b, e] }
  common = rb & gb
  tp += common.size
  fp += (gb - rb).size
  fn += (rb - gb).size
  rmap = rs.to_h { |b, e, f| [[b, e], f] }
  gs.each do |b, e, f|
    rf = rmap[[b, e]] or next
    aligned += 1
    a = f.split(",")
    r = rf.split(",")
    pos_ok += 1 if a[0, 4] == r[0, 4]
    base_ok += 1 if a[6] == r[6]
    read_ok += 1 if a[7] == r[7]
  end
end

prec = tp.zero? ? 0.0 : tp.fdiv(tp + fp)
rec = tp.zero? ? 0.0 : tp.fdiv(tp + fn)
f1 = (prec + rec).zero? ? 0.0 : 2 * prec * rec / (prec + rec)
pct = ->(a, b) { b.zero? ? "n/a" : format("%.4f", a.fdiv(b)) }

puts "sentences: #{sentences.size}"
puts "exact surface sequence: #{exact_surface} (#{pct.(exact_surface, sentences.size)})"
puts "exact surface + feature: #{exact_feature} (#{pct.(exact_feature, sentences.size)})"
puts "tokens: reference #{tp + fn}, kanaashi #{tp + fp}, same span #{tp}"
puts format("segmentation: precision %.4f recall %.4f F1 %.4f", prec, rec, f1)
puts "aligned tokens: #{aligned}; POS1-4 #{pct.(pos_ok, aligned)}, base form #{pct.(base_ok, aligned)}, reading #{pct.(read_ok, aligned)}"
diffs.first(show).each do |i, s, ref, got|
  puts "--- line #{i + 1}: #{s}"
  puts "  mecab:    #{ref.map { |a, b| "#{a}/#{b.split(",")[0, 2].join(",")}" }.join(" ")}"
  puts "  kanaashi: #{got.map { |a, b| "#{a}/#{b.split(",")[0, 2].join(",")}" }.join(" ")}"
end
exit(diffs.empty? ? 0 : 1)
