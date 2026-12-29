# ruby JIT dump.rb REPO IMAGE CORPUS OUTDIR [hold seconds]
require "fiddle"
require File.join(ARGV[0], "lib/wakachi")
tg = Wakachi::Tagger.new(Wakachi::Dictionary.load(ARGV[1]))
ls = File.readlines(ARGV[2], chomp: true, encoding: "UTF-8")
3.times { ls.each { |s| tg.count_tokens(s) } }
t = 5.times.map { a = Process.clock_gettime(Process::CLOCK_MONOTONIC); ls.each { |s| tg.count_tokens(s) }; Process.clock_gettime(Process::CLOCK_MONOTONIC) - a }.sort[2]
out = ARGV[3]; Dir.mkdir(out) unless Dir.exist?(out)
puts "pid #{$$} median #{t.round(3)}"
map = "/tmp/perf-#{$$}.map"
if File.exist?(map)
  rows = File.readlines(map).map { |l| a, n, name = l.chomp.split(" ", 3); [a.hex, n.hex, name] }
  File.write("#{out}/map.txt", rows.map { |a, n, s| format("%x %x %s\n", a, n, s) }.join)
  lo = rows.map(&:first).min; hi = rows.map { |a, n, _| a + n }.max
  File.binwrite("#{out}/code.bin", Fiddle::Pointer.new(lo)[0, hi - lo]); File.write("#{out}/base.txt", lo.to_s(16))
end
if ARGV[4]
  $stdout.flush; e = Process.clock_gettime(Process::CLOCK_MONOTONIC) + ARGV[4].to_f
  ls.each { |s| tg.count_tokens(s) } while Process.clock_gettime(Process::CLOCK_MONOTONIC) < e
end
