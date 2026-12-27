# frozen_string_literal: true

# Throughput of the other Ruby options the plan compares against, with the
# same protocol as bench/throughput.rb: load once, 3 warmup passes, 5 timed
# passes, sentence by sentence, count best-path tokens, no output.
#
#   natto  Ruby FFI binding to libmecab (C++ does the work). Uses DICDIR,
#          which should be the oracle built by script/build_oracle.sh.
#   suika  pure-Ruby analyzer with its own bundled IPADIC. DICDIR is ignored.
#
# Usage: ruby [--yjit|--zjit] bench/others.rb natto|suika DICDIR CORPUS REFERENCE.mecab
#
# REFERENCE.mecab is MeCab's output for CORPUS (mecab -d ORACLE < CORPUS).
# Agreement is exact surface sequence per sentence, so a fast system with
# different output shows up as such.
require "json"
require_relative "rss"

system_name, dicdir, corpus, reference = ARGV
clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }

jit = if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled? then "zjit"
      elsif defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled? then "yjit"
      else "interpreter"
      end

t = clock.()
case system_name
when "natto"
  require "natto"
  nm = Natto::MeCab.new("-d #{dicdir}")
  version = "natto #{Gem.loaded_specs["natto"].version}, libmecab #{nm.libpath}"
  count = lambda do |s|
    n = 0
    nm.parse(s) { |node| n += 1 unless node.is_eos? }
    n
  end
  surfaces = lambda do |s|
    out = []
    nm.parse(s) { |node| out << node.surface unless node.is_eos? }
    out
  end
when "suika"
  require "suika"
  tagger = Suika::Tagger.new
  version = "suika #{Gem.loaded_specs["suika"].version}"
  count = ->(s) { tagger.parse(s).size }
  surfaces = ->(s) { tagger.parse(s).map { _1.split("\t", 2).first } }
else
  abort "unknown system #{system_name}"
end
load_s = clock.() - t
GC.start
rss_after_load = RSS.current_kb # before the reference output is read

sentences = File.readlines(corpus, chomp: true, encoding: "UTF-8")
expected = File.read(reference, encoding: "UTF-8").split("EOS\n").map do |block|
  block.lines.map { _1.split("\t", 2).first }
end
ref_tokens = expected.sum(&:size)
same = sentences.each_index.count { |i| surfaces.(sentences[i]) == expected[i] }

run = lambda do
  n = 0
  sentences.each { |s| n += count.(s) }
  n
end

3.times { run.() }
times = []
tokens = nil
5.times do
  t = clock.()
  tokens = run.()
  times << clock.() - t
end
times.sort!
median = times[2]

puts JSON.pretty_generate(
  "system" => system_name,
  "version" => version,
  "ruby" => RUBY_DESCRIPTION,
  "jit" => jit,
  "load_s" => load_s.round(3),
  "sentences" => sentences.size,
  "same_surfaces_as_mecab" => same,
  "tokens" => tokens,
  "reference_tokens" => ref_tokens,
  "pass_s" => times.map { |x| x.round(3) },
  "median_s" => median.round(3),
  "min_s" => times[0].round(3),
  "tokens_per_s_median" => (ref_tokens / median).round,
  "sentences_per_s_median" => (sentences.size / median).round,
  "rss_kb_after_load_and_gc" => rss_after_load,
  "vm_hwm_kb" => RSS.peak_kb # includes the reference output held for agreement
)
