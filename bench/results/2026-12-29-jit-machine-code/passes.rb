require File.join(ARGV[0], "lib/wakachi")
tg = Wakachi::Tagger.new(Wakachi::Dictionary.load(ARGV[1]))
ls = File.readlines(ARGV[2], chomp: true, encoding: "UTF-8")
ARGV[3].to_i.times { ls.each { |s| tg.count_tokens(s) } }
