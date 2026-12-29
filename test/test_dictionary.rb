# frozen_string_literal: true

require "tmpdir"
require_relative "test_helper"

class TestDictionary < Minitest::Test
  def dic = WakachiTest.toy_dictionary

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
    tokens = (dic.token_start[sid]...dic.token_start[sid + 1]).map { |t| dic.token_feature(t).split(",")[7] }
    assert_equal %w[ニンキ ヒトケ], tokens, "file order is kept within a surface"
  end

  def test_unknown_templates_per_category
    kata = dic.categories.index { |c| c[0] == "KATAKANA" }
    assert_equal 1, dic.unk_count[kata]
    assert_equal 7000, dic.tok_cost[dic.unk_start[kata]]
  end

  def test_image_round_trip
    Dir.mktmpdir do |d|
      path = File.join(d, "toy.wakachi")
      dic.save(path)
      loaded = Wakachi::Dictionary.load(path)
      Wakachi::Dictionary::FIELDS.each { |f| assert_equal dic.public_send(f), loaded.public_send(f), f.to_s }
    end
  end

  def test_rejects_cost_outside_16_bits
    Dir.mktmpdir do |d|
      Dir.children(WakachiTest::TOY_DIR).each { |f| File.write(File.join(d, f), File.read(File.join(WakachiTest::TOY_DIR, f))) }
      File.write(File.join(d, "bad.csv"), "猫,2,2,40000,名詞,一般,*,*,*,*,猫,ネコ,ネコ\n")
      assert_raises(ArgumentError) { Wakachi::Compiler.compile(d) }
    end
  end

  def test_rejects_nul_byte_in_csv
    Dir.mktmpdir do |d|
      copy_toy(d)
      File.write(File.join(d, "bad.csv"), "猫,2,2,100,名詞,一般,*,*,*,*,猫\0ネコ,ネコ,ネコ\n")
      assert_raises(ArgumentError) { Wakachi::Compiler.compile(d) }
    end
  end

  def test_rejects_unknown_image_format
    Dir.mktmpdir do |d|
      path = File.join(d, "old.wakachi")
      File.open(path, "wb") { |f| Marshal.dump({ format: "wakachi-marshal-1", fields: {} }, f) }
      assert_raises(ArgumentError) { Wakachi::Dictionary.load(path) }
    end
  end

  def copy_toy(dir)
    Dir.children(WakachiTest::TOY_DIR).each { |f| File.write(File.join(dir, f), File.read(File.join(WakachiTest::TOY_DIR, f))) }
  end

  def test_image_does_not_depend_on_source_path
    Dir.mktmpdir do |d|
      other = File.join(d, "somewhere-else")
      Dir.mkdir(other)
      copy_toy(other)
      a = File.join(d, "a.wakachi")
      b = File.join(d, "b.wakachi")
      Wakachi::Compiler.compile(WakachiTest::TOY_DIR).save(a)
      Wakachi::Compiler.compile(other).save(b)
      assert_equal File.binread(a), File.binread(b)
    end
  end

  # EUC-JP A1 BD is U+2015 with glibc iconv and U+2014 with macOS iconv.
  def test_iconv_choice_for_euc_jp_dash
    Dir.mktmpdir do |d|
      copy_toy(d)
      File.write(File.join(d, "dash.csv"), "\u2014,2,2,3000,記号,一般,*,*,*,*,\u2014,\u2014,\u2014\n")
      Dir.children(d).each do |f|
        path = File.join(d, f)
        text = File.read(path, encoding: "UTF-8").sub("config-charset = UTF-8", "config-charset = EUC-JP")
        File.binwrite(path, text.encode("EUC-JP"))
      end
      { glibc: "\u2015", macos: "\u2014" }.each do |iconv, dash|
        dic = Wakachi::Compiler.compile(d, iconv: iconv)
        assert_includes dic.features, "記号,一般,*,*,*,*,#{dash},#{dash},#{dash}", iconv.to_s
        assert_equal iconv.to_s, dic.meta["iconv"]
      end
      assert_raises(ArgumentError) { Wakachi::Compiler.compile(d, iconv: :musl) }
    end
  end
end
