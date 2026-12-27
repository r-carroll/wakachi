# frozen_string_literal: true

# RSS after require + load, and objects allocated per sentence.
# Usage: ruby [--yjit] bench/memory.rb IMAGE
require "json"

def status(key) = File.read("/proc/self/status")[/#{key}:\s+(\d+)/, 1].to_i

rss_start = status("VmRSS")
require_relative "../lib/kanaashi"
GC.start
rss_required = status("VmRSS")
t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
tagger = Kanaashi::Tagger.new(Kanaashi::Dictionary.load(ARGV[0]))
load_s = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
GC.start
rss_loaded = status("VmRSS")
hwm_loaded = status("VmHWM")

# Invented sentences: about 10, 40 and 200 characters.
short = "昨日 Zoom で話した。"
medium = "来年の春に京都へ旅行したいので、今から少しずつ日本語の勉強を続けています。"
long = (medium + "えーと、なんか難しいけど、友達とカラオケに行くのも楽しみです。" + "海外でも盆栽の人気が高まっています。") * 2
long += "一日中雨だった。" while long.size < 200

def allocs(n = 20)
  GC.disable
  before = GC.stat(:total_allocated_objects)
  n.times { yield }
  after = GC.stat(:total_allocated_objects)
  GC.enable
  (after - before) / n
end

samples = { "short" => short, "medium" => medium, "long" => long }
samples.each_value { |s| 5.times { tagger.tokenize(s); tagger.count_tokens(s) } }
per = samples.to_h do |name, s|
  [name, {
    "chars" => s.size,
    "allocated_objects_tokenize" => allocs { tagger.tokenize(s) },
    "allocated_objects_count_tokens" => allocs { tagger.count_tokens(s) }
  }]
end

puts JSON.pretty_generate(
  "ruby" => RUBY_DESCRIPTION,
  "yjit" => defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?,
  "rss_kb_start" => rss_start,
  "rss_kb_after_require" => rss_required,
  "rss_kb_after_load_and_gc" => rss_loaded,
  "vm_hwm_kb_after_load" => hwm_loaded,
  "image_load_s" => load_s.round(3),
  "heap_live_slots_after_load" => GC.stat(:heap_live_slots),
  "per_sentence" => per
)
