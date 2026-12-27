# frozen_string_literal: true

# Profiles Tagger#count_tokens over the corpus (load excluded, 1 warmup pass,
# then PASSES profiled passes).
#
# Usage: ruby [--yjit] bench/profile.rb vernier|stackprof IMAGE CORPUS OUT [PASSES]
#   vernier    writes OUT as a Firefox Profiler JSON (open at profiler.firefox.com,
#              or `vernier view OUT`)
#   stackprof  writes OUT as a raw dump (`stackprof OUT --text`,
#              `stackprof --d3-flamegraph OUT > flame.html`)
require_relative "../lib/kanaashi"

tool, image, corpus, out, passes = ARGV
passes = (passes || 3).to_i
tagger = Kanaashi::Tagger.new(Kanaashi::Dictionary.load(image))
sentences = File.readlines(corpus, chomp: true, encoding: "UTF-8")
run = -> { sentences.each { |s| tagger.count_tokens(s) } }
run.()

case tool
when "vernier"
  require "vernier"
  Vernier.profile(out: out, interval: 200) { passes.times { run.() } }
when "stackprof"
  require "stackprof"
  StackProf.run(mode: :wall, interval: 200, raw: true, out: out) { passes.times { run.() } }
else
  abort "unknown tool #{tool}"
end
warn "wrote #{out}"
