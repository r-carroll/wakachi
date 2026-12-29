# frozen_string_literal: true

require "digest"

module Wakachi
  # Reads a MeCab *source* dictionary directory (IPADIC 2.7.0-20070801 layout)
  # and builds a Dictionary of packed arrays.
  #
  # What it follows from MeCab 0.996 (dictionary.cpp, connector.cpp,
  # char_property.cpp), and where it differs:
  #
  # - CSV rows are split into exactly 5 columns (surface, left id, right id,
  #   cost, feature), like tokenizeCSV(line, col, 5). IPADIC has no quoted
  #   fields; a row with a double quote is rejected rather than half-parsed.
  # - Costs must fit a signed 16-bit integer (MeCab stores them in a short).
  # - Rows are stable-sorted by surface bytes (UTF-8), like std::stable_sort
  #   with pair_1st_cmp. Homographs therefore keep file order, then line order.
  # - Text is converted to UTF-8 the way iconv converts it (see read_text):
  #   one character differs between Ruby's EUC-JP table, glibc and macOS.
  #   iconv: :glibc (default, Linux MeCab) or :macos (Homebrew MeCab).
  # - File order: MeCab takes *.csv files in readdir() order, which depends on
  #   the file system. Wakachi sorts file names by default so a build is the
  #   same on every machine. Pass file_order: :readdir to copy MeCab exactly.
  #   File order only matters for equal-cost ties between homographs.
  # - matrix.def: first line "lsize rsize", then "l r cost", stored at
  #   l + lsize * r (Connector::compile). l is the previous node's right id,
  #   r the next node's left id.
  class Compiler
    INT16 = (-32_768..32_767)

    ICONV_DASH = { glibc: "\u2015", macos: "\u2014" }.freeze

    def self.compile(dir, charset: nil, file_order: :sorted, iconv: :glibc, log: nil)
      new(dir, charset: charset, file_order: file_order, iconv: iconv, log: log).compile
    end

    def initialize(dir, charset:, file_order:, iconv:, log:)
      @dir = dir
      @file_order = file_order
      @iconv = iconv
      @dash = ICONV_DASH.fetch(iconv) { raise ArgumentError, "iconv must be :glibc or :macos, got #{iconv.inspect}" }
      @log = log
      @dicrc = parse_dicrc(File.join(dir, "dicrc"))
      @charset = charset || @dicrc.fetch("config-charset", "UTF-8")
    end

    def compile
      t0 = clock
      char_text = read_text("char.def")
      char_table = CharTable.parse(char_text)
      note "char.def: #{char_table.categories.size} categories (#{(clock - t0).round(2)} s)"

      t = clock
      lsize, rsize, matrix = parse_matrix(File.join(@dir, "matrix.def"))
      note "matrix.def: #{lsize}x#{rsize} (#{(clock - t).round(2)} s)"

      feature_blob = +"".b
      feature_offsets = {}
      intern = lambda do |f|
        feature_offsets[f] ||= begin
          off = feature_blob.bytesize
          feature_blob << f.b << "\0"
          off
        end
      end

      t = clock
      rows = [] # [surface (binary), left, right, cost, feature_id, seq]
      csv_files.each do |path|
        n = 0
        read_text(File.basename(path)).each_line do |line|
          line = line.chomp
          next if line.empty?

          surface, left, right, cost, feature = split_row(line, path)
          check_ids!(left, right, lsize, rsize, line)
          rows << [surface.b.freeze, left, right, cost, intern.call(feature), rows.size]
          n += 1
        end
        note "  #{File.basename(path)}: #{n} rows"
      end
      note "lexicon: #{rows.size} rows, #{feature_offsets.size} distinct features (#{(clock - t).round(2)} s)"

      t = clock
      rows.sort_by! { |r| [r[0], r[5]] } # stable by surface bytes
      surfaces_n = 0
      blob = +"".b
      surface_off = []
      token_start = []
      tok_left = []
      tok_right = []
      tok_cost = []
      tok_feature = []
      prev = nil
      rows.each_with_index do |(surface, left, right, cost, fid, _), i|
        if surface != prev
          surface_off << blob.bytesize
          token_start << i
          blob << surface
          surfaces_n += 1
          prev = surface
        end
        tok_left << left
        tok_right << right
        tok_cost << cost
        tok_feature << fid
      end
      surface_off << blob.bytesize
      token_start << rows.size
      lex_tokens = rows.size
      rows = nil

      first_lo = Array.new(256, 0)
      first_hi = Array.new(256, 0)
      s = 0
      256.times do |b|
        first_lo[b] = s
        s += 1 while s < surfaces_n && blob.getbyte(surface_off[s]) == b
        first_hi[b] = s
      end
      note "index: #{surfaces_n} distinct surfaces, #{blob.bytesize} bytes (#{(clock - t).round(2)} s)"

      # unk.def: same CSV shape, surface column is a category name.
      unk_start = Array.new(char_table.categories.size, 0)
      unk_count = Array.new(char_table.categories.size, 0)
      unk_rows = Hash.new { |h, k| h[k] = [] }
      read_text("unk.def").each_line do |line|
        line = line.chomp
        next if line.empty?

        name, left, right, cost, feature = split_row(line, "unk.def")
        check_ids!(left, right, lsize, rsize, line)
        id = char_table.category_id(name) or raise ArgumentError, "unk.def: category #{name} undefined in char.def"
        unk_rows[id] << [left, right, cost, intern.call(feature)]
      end
      char_table.categories.each_index do |id|
        list = unk_rows.fetch(id) { raise ArgumentError, "unk.def: no entry for #{char_table.categories[id][0]}" }
        unk_start[id] = tok_left.size
        unk_count[id] = list.size
        list.each do |left, right, cost, fid|
          tok_left << left
          tok_right << right
          tok_cost << cost
          tok_feature << fid
        end
      end

      note "compile: #{(clock - t0).round(2)} s"
      Dictionary.new(
        surface_blob: blob.freeze,
        surface_off: surface_off.freeze,
        token_start: token_start.freeze,
        first_lo: first_lo.freeze,
        first_hi: first_hi.freeze,
        tok_left: tok_left.freeze,
        tok_right: tok_right.freeze,
        tok_cost: tok_cost.freeze,
        tok_feature: tok_feature.freeze,
        lex_tokens: lex_tokens,
        feature_blob: feature_blob.freeze,
        unk_start: unk_start.freeze,
        unk_count: unk_count.freeze,
        lsize: lsize,
        rsize: rsize,
        matrix: matrix.freeze,
        categories: char_table.categories,
        char_table: char_table.table,
        bos_feature: @dicrc.fetch("bos-feature").freeze,
        max_grouping_size: Integer(@dicrc.fetch("max-grouping-size", "0"), 10).then { |v| v.zero? ? 24 : v },
        meta: {
          # The content of the inputs, not their path, so the same source
          # gives the same image bytes wherever it is unpacked.
          "source_sha256" => source_sha256,
          "charset" => @charset,
          "file_order" => @file_order.to_s,
          "iconv" => @iconv.to_s,
          "csv_files" => csv_files.map { |p| File.basename(p) }
        }.freeze
      )
    end

    private

    def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    def note(msg)
      @log&.puts(msg)
    end

    def csv_files
      @csv_files ||= begin
        names = Dir.children(@dir).select { |n| n.size >= 5 && n[-4..].downcase == ".csv" }
        names = names.sort if @file_order == :sorted
        names.map { |n| File.join(@dir, n) }
      end
    end

    def read_text(name)
      text = File.read(File.join(@dir, name), mode: "rb").force_encoding(@charset).encode("UTF-8")
      # JIS 0x213D (EUC-JP A1 BD): Ruby's converter and macOS iconv give
      # U+2014 EM DASH; glibc iconv gives U+2015 HORIZONTAL BAR. mecab-dict-index
      # uses the system iconv, so a sys.dic differs by platform. In IPADIC
      # 2.7.0-20070801 this is the only character in question (32 places in 4
      # CSV files). Follow the iconv the oracle was built with.
      text.tr!("\u2014", @dash) if Encoding.find(@charset) == Encoding::EUC_JP && @dash != "\u2014"
      text
    end

    # SHA-256 over every input file, by name, in sorted name order.
    def source_sha256
      names = %w[char.def dicrc matrix.def unk.def] + csv_files.map { |p| File.basename(p) }
      digest = Digest::SHA256.new
      names.sort.each { |n| digest << n << "\0" << File.binread(File.join(@dir, n)) << "\0" }
      digest.hexdigest
    end

    def parse_dicrc(path)
      conf = {}
      File.foreach(path, mode: "rb") do |line|
        line = line.chomp
        next if line.empty? || line.start_with?(";")

        key, value = line.split("=", 2)
        next unless value

        conf[key.strip] = value.strip
      end
      conf
    end

    def split_row(line, where)
      raise ArgumentError, "#{where}: quoted CSV field not supported: #{line}" if line.include?('"')
      raise ArgumentError, "#{where}: NUL byte not supported: #{line}" if line.include?("\0")

      cols = line.split(",", 5)
      raise ArgumentError, "#{where}: format error: #{line}" unless cols.size == 5 && !cols[0].empty?

      left = Integer(cols[1], 10)
      right = Integer(cols[2], 10)
      cost = Integer(cols[3], 10)
      raise ArgumentError, "#{where}: cost #{cost} does not fit 16 bits: #{line}" unless INT16.cover?(cost)

      [cols[0], left, right, cost, cols[4]]
    end

    def check_ids!(left, right, lsize, rsize, line)
      return if left >= 0 && right >= 0 && left < lsize && right < rsize

      raise ArgumentError, "invalid context ids: #{line}"
    end

    def parse_matrix(path)
      lsize = rsize = nil
      matrix = nil
      File.foreach(path, mode: "rb").with_index do |line, i|
        a, b, c = line.split
        if i.zero?
          lsize = Integer(a, 10)
          rsize = Integer(b, 10)
          matrix = Array.new(lsize * rsize, 0)
          next
        end
        next if a.nil?

        l = Integer(a, 10)
        r = Integer(b, 10)
        raise ArgumentError, "matrix.def: index out of range: #{line}" unless l < lsize && r < rsize

        cost = Integer(c, 10)
        raise ArgumentError, "matrix.def: cost does not fit 16 bits: #{line}" unless INT16.cover?(cost)

        matrix[l + lsize * r] = cost
      end
      [lsize, rsize, matrix]
    end
  end
end
