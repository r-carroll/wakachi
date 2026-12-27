# frozen_string_literal: true

require_relative "test_helper"

class TestTagger < Minitest::Test
  def tagger = (@tagger ||= Kanaashi::Tagger.new(KanaashiTest.toy_dictionary))

  def surfaces(text) = tagger.tokenize(text).map(&:surface)

  def test_viterbi_picks_the_cheaper_path
    # 東京都 (4000) beats 東京 + 都 (3000 + 4000 + connection 200)
    assert_equal %w[東京都 に 住む], surfaces("東京都に住む")
  end

  def test_homograph_cheaper_reading_wins
    assert_equal "ニンキ", tagger.tokenize("人気").first.feature.split(",")[7]
  end

  def test_unknown_katakana_groups_into_one_node
    nodes = tagger.tokenize("パソコンに")
    assert_equal %w[パソコン に], nodes.map(&:surface)
    assert nodes.first.unknown
  end

  def test_spaces_are_skipped_but_counted_in_offsets
    nodes = tagger.tokenize("  東京")
    assert_equal ["東京"], nodes.map(&:surface)
    assert_equal 2, nodes.first.byte_begin
  end

  def test_empty_and_whitespace_only
    assert_equal [], tagger.tokenize("")
    assert_equal [], tagger.tokenize("   ")
    assert_equal "EOS\n", tagger.parse("")
  end

  def test_long_input_does_not_recurse
    text = "東京都に住む" * 400
    assert_operator text.size, :>=, 2000
    assert_equal 1200, tagger.tokenize(text).size
  end

  def test_parse_round_trip
    text = "東京都に住むパソコン"
    lines = tagger.parse(text).lines(chomp: true)
    assert_equal "EOS", lines.pop
    assert_equal tagger.tokenize(text).map(&:surface), lines.map { |l| l.split("\t").first }
  end

  def test_count_tokens_matches_tokenize
    text = "東京都に住むパソコン人気"
    assert_equal tagger.tokenize(text).size, tagger.count_tokens(text)
  end
end
