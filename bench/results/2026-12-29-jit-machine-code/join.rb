d = ARGV[0]; base = File.read("#{d}/base.txt").hex
map = File.readlines("#{d}/map.txt").map { |l| a, n, s = l.chomp.split(" ", 3); [a.hex, n.hex, s] }.sort_by(&:first)
sec = File.read("#{d}.sample")[/Sort by top of stack.*?\n\n/m]
jit = {}; rt = Hash.new(0)
sec.each_line { |l|
  if l =~ /\[0x(\h+)\]\s+(\d+)$/ && l.include?("???") then jit[$1.hex] = $2.to_i
  elsif l =~ /^\s+(\S.*?)\s+\(in (.*?)\).*?\s(\d+)$/ && $1 != "kevent" && $1 != "???" then rt["#{$1}"] += $3.to_i end }
tot = jit.values.sum + rt.values.sum
puts "total #{tot} jit #{jit.values.sum} runtime #{rt.values.sum}"
puts "runtime: " + rt.sort_by { -_2 }.first(8).map { |k, v| "#{k} #{(100.0*v/tot).round(1)}%" }.join(", ")
by = Hash.new(0)
jit.each { |a, c| r = map.reverse_each.find { |x| x[0] <= a && a < x[0] + x[1] } ; by[r ? r[2][/^\S+ *\S*/] : "none"] += c }
puts by.sort_by { -_2 }.first(25).map { |k, v| "  %5.1f%% %s" % [100.0*v/tot, k] }
# annotated listing
File.open("#{d}/ann.txt", "w") { |f| i = 0
  File.foreach("#{d}/code.s") { |l| next unless l =~ /^\s*(\h+):\s+(.*)/
    a = $1.hex; a += base if a < base; txt = $2
    while i < map.size && map[i][0] <= a; f.puts "## #{map[i][2]}" ; i += 1; end
    f.puts "%6s  %x  %s" % [jit[a], a - base, txt] } }
