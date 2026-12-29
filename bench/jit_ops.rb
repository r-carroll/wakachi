# frozen_string_literal: true

# Marginal cost of one operation in a hot loop, per JIT. Each kernel is the same
# counting loop with 0, 2 or 4 copies of one operation, written to a file of its
# own and run in a process of its own: kernels sharing a process, or a call site,
# affected each other's compilation. "chained" operations wait for the previous
# result (latency); "independent" ones can overlap (throughput).
# Usage: ruby bench/jit_ops.rb [ROUNDS]
require "rbconfig"
require "tmpdir"

ROUNDS = (ARGV[0] || 3).to_i
OPS = {
  "add, chained" => "x = (x + y) & 1023",
  "add, independent" => "x += i & 1023",
  "Array#[], chained" => "x = a%d[x]",
  "Array#[], independent" => "x += a%d[i & 1023]", # includes one "add, independent"
  "Array#[]=" => "a%d[i & 1023] = i",
  "getbyte, chained" => "x = s.getbyte(x)",
  "getbyte, independent" => "x += s.getbyte(i & 1023)", # likewise
}.freeze

def program(body, copies)
  <<~RUBY
    def kernel(n, a0, a1, a2, a3, s, y)
      i = 0
      x = 1
      while i < n
        #{Array.new(copies) { |k| body.sub("%d", k.to_s) }.join("\n    ")}
        i += 1
      end
      x
    end
    rng = Random.new(1)
    a0, a1, a2, a3 = Array.new(4) { (0...1024).to_a.shuffle(random: rng) }
    s = Array.new(1024) { rng.rand(256) }.pack("C*")
    i = 0
    while i < 200
      kernel(1000, a0, a1, a2, a3, s, 7)
      i += 1
    end
    t = []
    while t.size < 7
      b = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      kernel(3_000_000, a0, a1, a2, a3, s, 7)
      t << Process.clock_gettime(Process::CLOCK_MONOTONIC) - b
    end
    puts t.sort[3] / 3_000_000 * 1e9
  RUBY
end

Dir.mktmpdir do |dir|
  results = Hash.new { |h, k| h[k] = [] }
  ROUNDS.times do
    OPS.each_with_index do |(name, body), oi|
      [0, 2, 4].each do |copies|
        path = File.join(dir, "k#{oi}_#{copies}.rb")
        File.write(path, program(body, copies))
        %w[yjit zjit].each { |j| results[[name, copies, j]] << IO.popen([RbConfig.ruby, "--#{j}", path], &:read).to_f }
      end
    end
  end
  puts "ns per iteration with 0 / 2 / 4 copies (median of #{ROUNDS} processes), and ns per copy (4 vs 2)"
  OPS.each_key do |name|
    puts format("%-22s", name) + %w[yjit zjit].map { |j|
      a, b, c = [0, 2, 4].map { |n| results[[name, n, j]].sort[ROUNDS / 2] }
      format("  %s %5.2f %5.2f %5.2f => %5.2f", j, a, b, c, (c - b) / 2)
    }.join
  end
end
