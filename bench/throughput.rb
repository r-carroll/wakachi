# frozen_string_literal: true

# Warm-process throughput: load the image once, run the corpus 3 times as
# warmup, then 5 timed passes, sentence by sentence. No output, so IO and
# printing are not timed.
#
# Usage: ruby [--yjit|--zjit] bench/throughput.rb IMAGE CORPUS [REFERENCE_TOKENS] [METHOD]
#
# METHOD is count_tokens (default: counts the best path, builds no Node
# objects) or tokenize (builds a Node with surface and feature per token).
# Compare tokenize, not count_tokens, with natto and Suika in bench/others.rb:
# they build a result per token too.
#
# chars/s counts Unicode code points. tokens/s divides MeCab's token count
# for the same corpus (REFERENCE_TOKENS) by Wakachi's time, so a system that
# over-splits cannot inflate its own rate.
require "json"
require_relative "../lib/wakachi"
require_relative "rss"

image, corpus, ref_tokens, meth = ARGV
meth ||= "count_tokens"
ref_tokens = ref_tokens&.to_i
clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }

jit = if defined?(RubyVM::ZJIT) && RubyVM::ZJIT.enabled? then "zjit"
      elsif defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled? then "yjit"
      else "interpreter"
      end

t = clock.()
tagger = Wakachi::Tagger.new(Wakachi::Dictionary.load(image))
load_s = clock.() - t

sentences = File.readlines(corpus, chomp: true, encoding: "UTF-8")
chars = sentences.sum(&:size)
bytes = sentences.sum(&:bytesize)

count = case meth
        when "count_tokens" then ->(s) { tagger.count_tokens(s) }
        when "tokenize" then ->(s) { tagger.tokenize(s).size }
        else abort "METHOD must be count_tokens or tokenize, got #{meth}"
        end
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

result = {
  "ruby" => RUBY_DESCRIPTION,
  "jit" => jit,
  "method" => meth,
  "image_load_s" => load_s.round(3),
  "sentences" => sentences.size,
  "chars" => chars,
  "bytes" => bytes,
  "wakachi_tokens" => tokens,
  "reference_tokens" => ref_tokens,
  "pass_s" => times.map { |x| x.round(3) },
  "median_s" => median.round(3),
  "min_s" => times[0].round(3),
  "chars_per_s_median" => (chars / median).round,
  "tokens_per_s_median" => ((ref_tokens || tokens) / median).round,
  "sentences_per_s_median" => (sentences.size / median).round,
  "vm_hwm_kb" => RSS.peak_kb
}
puts JSON.pretty_generate(result)
