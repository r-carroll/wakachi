# frozen_string_literal: true

# Warm-process throughput: load the image once, run the corpus 3 times as
# warmup, then 5 timed passes. Tokenizes sentence by sentence and counts the
# best-path tokens (no Node objects, no output), so IO and printing are not
# timed.
#
# Usage: ruby [--yjit|--zjit] bench/throughput.rb IMAGE CORPUS [REFERENCE_TOKENS]
#
# chars/s counts Unicode code points. tokens/s divides MeCab's token count
# for the same corpus (REFERENCE_TOKENS) by Kanaashi's time, so a system that
# over-splits cannot inflate its own rate.
require "json"
require_relative "../lib/kanaashi"

image, corpus, ref_tokens = ARGV
ref_tokens = ref_tokens&.to_i
clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }

jit = if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled? then "zjit"
      elsif defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled? then "yjit"
      else "interpreter"
      end

t = clock.()
tagger = Kanaashi::Tagger.new(Kanaashi::Dictionary.load(image))
load_s = clock.() - t

sentences = File.readlines(corpus, chomp: true, encoding: "UTF-8")
chars = sentences.sum(&:size)
bytes = sentences.sum(&:bytesize)

run = lambda do
  n = 0
  sentences.each { |s| n += tagger.count_tokens(s) }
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

result = {
  "ruby" => RUBY_DESCRIPTION,
  "jit" => jit,
  "image_load_s" => load_s.round(3),
  "sentences" => sentences.size,
  "chars" => chars,
  "bytes" => bytes,
  "kanaashi_tokens" => tokens,
  "reference_tokens" => ref_tokens,
  "pass_s" => times.map { |x| x.round(3) },
  "median_s" => median.round(3),
  "min_s" => times[0].round(3),
  "chars_per_s_median" => (chars / median).round,
  "tokens_per_s_median" => ((ref_tokens || tokens) / median).round,
  "sentences_per_s_median" => (sentences.size / median).round,
  "vm_hwm_kb" => File.read("/proc/self/status")[/VmHWM:\s+(\d+)/, 1].to_i
}
puts JSON.pretty_generate(result)
