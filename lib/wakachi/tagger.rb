# frozen_string_literal: true

module Wakachi
  Node = Struct.new(:surface, :feature, :byte_begin, :byte_end, :left_id, :right_id, :word_cost, :cost, :unknown) do
    def pos = feature.split(",", 5)[0, 4]
  end

  # Lattice + Viterbi, following MeCab 0.996 Tokenizer::lookup
  # (tokenizer.cpp) and Viterbi::viterbi / connect (viterbi.cpp) step by step:
  #
  # - Positions are UTF-8 byte offsets. A lookup runs at position p only when
  #   some node ends at p (BOS ends at 0).
  # - A lookup first skips characters that share a category with U+0020
  #   (SPACE in IPADIC). The skipped bytes belong to the node (rlength) but
  #   not to its surface.
  # - Dictionary hits are added for every prefix and every homograph token.
  #   If there was a hit and the first character's category has INVOKE=0, no
  #   unknown nodes are added.
  # - Otherwise unknown nodes come from unk.def for the first character's
  #   default category: one for the whole same-category run when GROUP=1 (if
  #   the run is at most max-grouping-size characters), and one for each
  #   length 1..LENGTH. If nothing was added at all, one single-character
  #   unknown node is added.
  # - MeCab keeps nodes in linked lists that it prepends to. Wakachi stores
  #   nodes in creation order and walks them backwards, so every loop sees
  #   candidates in the same order as MeCab, and ties go the same way
  #   (first strictly smaller cost wins).
  # - EOS connects at the last position that has nodes ending at it.
  #
  # Not implemented: partial parsing / boundary constraints, N-best, the
  # 65535-byte lookup cap, user dictionaries, rewrite.def.
  #
  # The lattice is struct-of-arrays and reused between sentences; Node objects
  # are made only for the best path.
  class Tagger
    attr_reader :dictionary

    def initialize(dictionary)
      @dic = dictionary
      @dictionary = dictionary
      @char_table = dictionary.char_table
      @space_info = @char_table[0x20]
      @matrix = dictionary.matrix
      @lsize = dictionary.lsize
      @tok_left = dictionary.tok_left
      @tok_right = dictionary.tok_right
      @tok_cost = dictionary.tok_cost
      @token_start = dictionary.token_start
      @unk_start = dictionary.unk_start
      @unk_count = dictionary.unk_count
      @max_grouping_size = dictionary.max_grouping_size

      # reusable lattice buffers
      @n_tok = []     # token index (lexicon or unk)
      @n_begin = []   # surface begin byte (after skipped spaces)
      @n_end = []     # end byte
      @n_cost = []    # best path cost to this node
      @n_prev = []    # best predecessor node index (-1 for BOS)
      @n_enext = []   # next node ending at the same position (MeCab enext)
      @n_unk = []     # true for unknown-word nodes
      @n_rc = []      # right id, set when the node is connected (BOS: 0), so
                      # the inner connect loop reads it without going through
                      # n_tok and tok_right
      @ends = []      # head of the "ends at p" list, -1 if none
      @mblen = 0
    end

    # Best path as Node objects (BOS/EOS excluded).
    def tokenize(text)
      text = prepare(text)
      eos_prev = run(text)
      path_nodes(text, eos_prev)
    end

    # MeCab's default output: "surface\tfeature\n" per node, then "EOS\n".
    def parse(text)
      out = +""
      tokenize(text).each { |n| out << n.surface << "\t" << n.feature << "\n" }
      out << "EOS\n"
    end

    # Surfaces only; avoids building Node objects (for benchmarks).
    def count_tokens(text)
      text = prepare(text)
      k = run(text)
      n = 0
      while k > 0 # node 0 is BOS
        n += 1
        k = @n_prev[k]
      end
      n
    end

    private

    def prepare(text)
      text = text.encode(Encoding::UTF_8) unless text.encoding == Encoding::UTF_8
      raise ArgumentError, "invalid UTF-8" unless text.valid_encoding?

      text
    end

    # MeCab CharProperty::getCharInfo with utf8_to_ucs2: returns the packed
    # char info and sets @mblen.
    def char_info(bytes, p, limit)
      if p >= limit
        # MeCab reads the terminating NUL here: code point 0, one byte.
        @mblen = 1
        return @char_table[0]
      end
      b0 = bytes.getbyte(p)
      len = limit - p
      if b0 < 0x80
        @mblen = 1
        cp = b0
      elsif len >= 2 && (b0 & 0xe0) == 0xc0
        @mblen = 2
        cp = ((b0 & 0x1f) << 6) | (bytes.getbyte(p + 1) & 0x3f)
      elsif len >= 3 && (b0 & 0xf0) == 0xe0
        @mblen = 3
        cp = ((b0 & 0x0f) << 12) | ((bytes.getbyte(p + 1) & 0x3f) << 6) | (bytes.getbyte(p + 2) & 0x3f)
      elsif len >= 4 && (b0 & 0xf8) == 0xf0
        @mblen = 4
        cp = 0
      else
        @mblen = 1
        cp = 0
      end
      # char.bin has 0xffff entries, so for U+FFFF MeCab reads just past the
      # end of the mapped file, where the page is zero-filled: no categories.
      cp < 0xffff ? @char_table[cp] : 0
    end

    # Returns the index of EOS's predecessor (the last node of the best path),
    # or -1 for an empty sentence.
    def run(text)
      len = text.bytesize
      n_tok = @n_tok
      n_begin = @n_begin
      n_end = @n_end
      n_cost = @n_cost
      n_prev = @n_prev
      n_enext = @n_enext
      n_unk = @n_unk
      n_rc = @n_rc
      ends = @ends
      ends.fill(-1, 0, len + 1)

      # node 0 = BOS
      n_tok[0] = -1
      n_begin[0] = 0
      n_end[0] = 0
      n_cost[0] = 0
      n_prev[0] = -1
      n_enext[0] = -1
      n_unk[0] = false
      n_rc[0] = 0
      ends[0] = 0
      count = 1

      matrix = @matrix
      lsize = @lsize
      tok_left = @tok_left
      tok_right = @tok_right
      tok_cost = @tok_cost

      pos = 0
      while pos < len
        if ends[pos] >= 0
          first = count
          count = lookup(text, pos, len, count)
          # connect: walk this position's new nodes newest first, like
          # MeCab's bnext list.
          k = count - 1
          while k >= first
            t = n_tok[k]
            base = lsize * tok_left[t]
            wcost = tok_cost[t]
            best = 2_147_483_647
            best_l = -1
            l = ends[pos]
            while l >= 0
              c = n_cost[l] + matrix[n_rc[l] + base] + wcost
              if c < best
                best = c
                best_l = l
              end
              l = n_enext[l]
            end
            n_cost[k] = best
            n_prev[k] = best_l
            n_rc[k] = tok_right[t]
            x = n_end[k]
            if x <= len
              n_enext[k] = ends[x]
              ends[x] = k
            end
            k -= 1
          end
        end
        pos += 1
      end

      # EOS: left id 0, word cost 0, connects at the last position with nodes.
      p = len
      p -= 1 while p > 0 && ends[p] < 0
      best = 2_147_483_647
      best_l = -1
      l = ends[p]
      while l >= 0
        c = n_cost[l] + matrix[n_rc[l]]
        if c < best
          best = c
          best_l = l
        end
        l = n_enext[l]
      end
      @eos_cost = best
      best_l
    end

    def path_nodes(text, k)
      dic = @dic
      out = []
      while k > 0
        t = @n_tok[k]
        b = @n_begin[k]
        e = @n_end[k]
        out << Node.new(
          text.byteslice(b, e - b), dic.token_feature(t), b, e,
          @tok_left[t], @tok_right[t], @tok_cost[t], @n_cost[k], @n_unk[k]
        )
        k = @n_prev[k]
      end
      out.reverse!
    end

    def add_node(count, tok, begin2, end3, unk)
      @n_tok[count] = tok
      @n_begin[count] = begin2
      @n_end[count] = end3
      @n_unk[count] = unk
      count + 1
    end

    def add_unknown(count, cat, begin2, end3)
      s = @unk_start[cat]
      e = s + @unk_count[cat]
      while s < e
        count = add_node(count, s, begin2, end3, true)
        s += 1
      end
      count
    end

    # Tokenizer::lookup. Appends this position's nodes; returns the new count.
    def lookup(text, pos, len, count)
      first = count
      mask = CharTable::TYPE_MASK
      # seekToOtherType(begin, end, space_, &cinfo, &mblen, &clen)
      c = @space_info
      p = pos
      cinfo = 0
      while p != len
        cinfo = char_info(text, p, len)
        break if (c & cinfo & mask).zero?

        p += @mblen
        c = cinfo
      end
      begin2 = p
      mblen = @mblen

      if begin2 < len
        token_start = @token_start
        @dic.each_prefix(text, begin2, len) do |sid, blen|
          t = token_start[sid]
          te = token_start[sid + 1]
          while t < te
            count = add_node(count, t, begin2, begin2 + blen, false)
            t += 1
          end
        end
      end

      return count if count > first && ((cinfo >> 31) & 1).zero? # hit and INVOKE=0

      cat = (cinfo >> 18) & 0xff
      begin3 = begin2 + mblen
      group_begin3 = -1

      if begin3 > len
        count = add_unknown(count, cat, begin2, begin3)
        return count if count > first
      end

      if ((cinfo >> 30) & 1) == 1 # GROUP
        tmp = begin3
        # seekToOtherType(begin3, end, cinfo, &fail, &mblen, &clen)
        cc = cinfo
        q = begin3
        clen = 0
        while q != len
          f = char_info(text, q, len)
          break if (cc & f & mask).zero?

          q += @mblen
          clen += 1
          cc = f
        end
        count = add_unknown(count, cat, begin2, q) if clen <= @max_grouping_size
        group_begin3 = q
        begin3 = tmp
      end

      length = (cinfo >> 26) & 0xf
      i = 1
      while i <= length
        break if begin3 > len

        # MeCab's `continue` here does not advance begin3, so once a length
        # equals the group span, the remaining lengths are skipped too.
        unless begin3 == group_begin3
          count = add_unknown(count, cat, begin2, begin3)
          f = char_info(text, begin3, len)
          break if (cinfo & f & mask).zero?

          begin3 += @mblen
        end
        i += 1
      end

      count = add_unknown(count, cat, begin2, begin3) if count == first
      count
    end
  end
end
