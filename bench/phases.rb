# frozen_string_literal: true

# Time of the trie walk alone (each_prefix from every character start) and of
# all of count_tokens, without a profiler: 3 warmup passes, median of 5.
# count_tokens skips positions no node ends at, so the walk is a slight
# overestimate of its share.
# Usage: ruby [--yjit|--zjit] bench/phases.rb REPO IMAGE CORPUS
require File.join(File.expand_path(ARGV[0]), "lib/wakachi")
dic = Wakachi::Dictionary.load(ARGV[1]); tg = Wakachi::Tagger.new(dic)
ls = File.readlines(ARGV[2], chomp: true, encoding: "UTF-8")
st = ls.map { |s| o = 0; s.each_char.map { |c| x = o; o += c.bytesize; x } }
ck = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
walk = -> { ls.each_with_index { |s, i| n = s.bytesize; st[i].each { |p| dic.each_prefix(s, p, n) { |a, b| a } } } }
full = -> { ls.each { |s| tg.count_tokens(s) } }
{ walk: walk, full: full }.each { |k, f| 3.times { f.() }; x = 5.times.map { a = ck.(); f.(); ck.() - a }.sort; print "#{k} #{x[2].round(3)}  " }
puts
