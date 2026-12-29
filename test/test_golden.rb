# frozen_string_literal: true

require_relative "test_helper"

# Golden file: test/fixtures/golden.mecab is MeCab 0.996's output for
# test/fixtures/sentences.txt with IPADIC 2.7.0-20070801 compiled from the
# pinned source tarball (provenance/SOURCES.md). Every sentence must match
# surface and feature exactly.
class TestGolden < Minitest::Test
  def setup
    path = WakachiTest.ipadic_image
    skip "set WAKACHI_IMAGE to a compiled IPADIC image (script/compile.rb)" unless path
    @tagger = (self.class.instance_variable_get(:@tagger) ||
               self.class.instance_variable_set(:@tagger, Wakachi::Tagger.new(Wakachi::Dictionary.load(path))))
  end

  def test_every_fixture_sentence_matches_mecab
    sentences = File.readlines(File.join(WakachiTest::FIXTURES, "sentences.txt"), chomp: true, encoding: "UTF-8")
    golden = File.read(File.join(WakachiTest::FIXTURES, "golden.mecab"), encoding: "UTF-8").split(/^EOS\n/)
    assert_equal sentences.size, golden.size
    sentences.each_with_index do |s, i|
      assert_equal golden[i] + "EOS\n", @tagger.parse(s), "line #{i + 1}: #{s.inspect}"
    end
  end

  # MeCab reads U+FFFF's char info past the end of char.bin and gets zeros, so
  # it never groups with its neighbours (found by script/fuzz.rb).
  def test_u_ffff_is_never_grouped
    assert_equal %W[\uFFFF \uFFFF \uFFFD], @tagger.tokenize("\uFFFF\uFFFF\uFFFD").map(&:surface)
  end

  def test_homograph_reading_in_lattice
    # Both 人気 readings are in IPADIC; in this sentence Viterbi picks ニンキ.
    node = @tagger.tokenize("盆栽は海外でも人気があります。").find { |n| n.surface == "人気" }
    assert_equal "ニンキ", node.feature.split(",")[7]
  end
end
