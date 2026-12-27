# frozen_string_literal: true

require "tmpdir"
require_relative "test_helper"

class TestDictionary < Minitest::Test
  def dic = KanaashiTest.toy_dictionary

  def prefixes(text, start = 0)
    out = []
    b = text.b
    dic.each_prefix(b, start, b.bytesize) { |sid, len| out << [dic.surface(sid), len] }
    out
  end

  def test_common_prefix_search_shortest_first
    assert_equal [["東京", 6], ["東京都", 9]], prefixes("東京都に住む")
  end

  def test_prefix_search_from_an_offset
    assert_equal [["都", 3]], prefixes("東京都に住む", 6)
    assert_equal [["住む", 6]], prefixes("東京都に住む", 12)
    assert_equal [], prefixes("東京都に住む", 15) # む alone is not a word
  end

  def test_homographs_share_one_surface
    sid = nil
    dic.each_prefix("人気".b, 0, 6) { |s, _| sid = s }
    tokens = (dic.token_start[sid]...dic.token_start[sid + 1]).map { |t| dic.features[dic.tok_feature[t]].split(",")[7] }
    assert_equal %w[ニンキ ヒトケ], tokens, "file order is kept within a surface"
  end

  def test_unknown_templates_per_category
    kata = dic.categories.index { |c| c[0] == "KATAKANA" }
    assert_equal 1, dic.unk_count[kata]
    assert_equal 7000, dic.tok_cost[dic.unk_start[kata]]
  end

  def test_image_round_trip
    Dir.mktmpdir do |d|
      path = File.join(d, "toy.kanaashi")
      dic.save(path)
      loaded = Kanaashi::Dictionary.load(path)
      Kanaashi::Dictionary::FIELDS.each { |f| assert_equal dic.public_send(f), loaded.public_send(f), f.to_s }
    end
  end

  def test_rejects_cost_outside_16_bits
    Dir.mktmpdir do |d|
      Dir.children(KanaashiTest::TOY_DIR).each { |f| File.write(File.join(d, f), File.read(File.join(KanaashiTest::TOY_DIR, f))) }
      File.write(File.join(d, "bad.csv"), "猫,2,2,40000,名詞,一般,*,*,*,*,猫,ネコ,ネコ\n")
      assert_raises(ArgumentError) { Kanaashi::Compiler.compile(d) }
    end
  end
end
