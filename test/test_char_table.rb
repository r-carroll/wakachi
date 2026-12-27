# frozen_string_literal: true

require_relative "test_helper"

class TestCharTable < Minitest::Test
  def table = Kanaashi::CharTable.parse(File.read(File.join(KanaashiTest::TOY_DIR, "char.def")))

  def test_categories_in_definition_order
    assert_equal %w[DEFAULT SPACE KANJI HIRAGANA KATAKANA ALPHA], table.categories.map(&:first)
  end

  def test_range_lookup
    t = table
    kata = t.info("パ".ord)
    assert_equal 4, Kanaashi::CharTable.default_type(kata)
    assert Kanaashi::CharTable.invoke?(kata)
    assert Kanaashi::CharTable.group?(kata)
    assert_equal 2, Kanaashi::CharTable.length(kata)
    assert_equal 0, Kanaashi::CharTable.default_type(t.info("!".ord)), "unmapped code points are DEFAULT"
  end

  def test_outside_bmp_reads_code_point_zero
    t = table
    assert_equal t.info(0), t.info(0x20BB7)
  end

  def test_multiple_categories_set_every_bit
    t = Kanaashi::CharTable.parse(<<~DEF)
      DEFAULT 0 1 0
      SPACE 0 1 0
      KANJI 0 0 2
      KANJINUMERIC 1 1 0
      0x4E00 KANJINUMERIC KANJI
    DEF
    info = t.info(0x4E00)
    assert_equal 3, Kanaashi::CharTable.default_type(info)
    assert_equal (1 << 2) | (1 << 3), Kanaashi::CharTable.type(info)
    assert Kanaashi::CharTable.invoke?(info), "flags come from the first category"
  end

  def test_rejects_undefined_category
    assert_raises(ArgumentError) { Kanaashi::CharTable.parse("DEFAULT 0 1 0\nSPACE 0 1 0\n0x41 ALPHA\n") }
  end
end
