# frozen_string_literal: true

module Wakachi
  # A compiled dictionary held as packed arrays (plan section 3, "Option C":
  # the compact trie that ships by default).
  #
  # The lexicon trie is a sorted array of distinct surfaces, stored as one
  # binary String (surface_blob) plus byte offsets (surface_off). Surfaces are
  # sorted by UTF-8 bytes, so every prefix of the input selects one contiguous
  # range of surfaces. common_prefix_search narrows that range one input byte
  # at a time with two binary searches, and reports a hit whenever the first
  # surface in the range is exactly as long as the prefix. No substring is
  # allocated during the search.
  #
  # Tokens are parallel Integer arrays (tok_left, tok_right, tok_cost,
  # tok_feature). Surface s owns tokens token_start[s]...token_start[s + 1].
  # tok_feature stores byte offsets into feature_blob (NUL-terminated UTF-8
  # strings, avoiding one Ruby String allocation per lexicon row).
  # Unknown-word templates from unk.def follow the lexicon tokens; category c
  # owns unk_start[c], unk_count[c] of them.
  class Dictionary
    FIELDS = %i[
      surface_blob surface_off token_start first_lo first_hi
      tok_left tok_right tok_cost tok_feature lex_tokens feature_blob
      unk_start unk_count lsize rsize matrix categories char_table
      bos_feature max_grouping_size meta
    ].freeze

    UINT32_FIELDS = %i[surface_off token_start tok_left tok_right tok_feature char_table].freeze
    INT16_FIELDS = %i[tok_cost matrix].freeze

    attr_reader(*FIELDS)

    def initialize(**fields)
      missing = FIELDS - fields.keys
      raise ArgumentError, "missing fields: #{missing.join(", ")}" unless missing.empty?

      FIELDS.each { |f| instance_variable_set(:"@#{f}", fields.fetch(f)) }
    end

    def surfaces_count = @surface_off.size - 1

    def surface(sid)
      @surface_blob.byteslice(@surface_off[sid], @surface_off[sid + 1] - @surface_off[sid]).force_encoding(Encoding::UTF_8)
    end

    def token_feature(tid)
      off = @tok_feature[tid]
      fin = @feature_blob.index("\0", off)
      @feature_blob.byteslice(off, fin - off).force_encoding(Encoding::UTF_8)
    end

    def features
      @feature_blob.split("\0").each { |s| s.force_encoding(Encoding::UTF_8) }
    end

    # Calls the block with (surface_id, byte_length) for every surface that is
    # a prefix of bytes[start...limit], shortest first (the order of Darts'
    # commonPrefixSearch).
    def each_prefix(bytes, start, limit)
      return if start >= limit

      blob = @surface_blob
      off = @surface_off
      b = bytes.getbyte(start)
      lo = @first_lo[b]
      hi = @first_hi[b]
      d = 1
      pos = start + 1
      while lo < hi
        # Every surface in lo...hi starts with bytes[start, d].
        if off[lo + 1] - off[lo] == d
          yield lo, d
          lo += 1
          break if lo >= hi
        end
        break if pos >= limit

        c = bytes.getbyte(pos)
        # lower bound: first surface whose byte at depth d is >= c
        l = lo
        h = hi
        while l < h
          m = (l + h) >> 1
          if blob.getbyte(off[m] + d) < c
            l = m + 1
          else
            h = m
          end
        end
        lo = l
        # upper bound: first surface whose byte at depth d is > c
        h = hi
        while l < h
          m = (l + h) >> 1
          if blob.getbyte(off[m] + d) <= c
            l = m + 1
          else
            h = m
          end
        end
        hi = l
        d += 1
        pos += 1
      end
    end

    def self.load(path)
      data = File.open(path, "rb") { |f| Marshal.load(f) } # rubocop:disable Security/MarshalLoad
      raise ArgumentError, "#{path} is not a Wakachi image" unless data.is_a?(Hash) && data[:format] == IMAGE_FORMAT

      fields = data.fetch(:fields)
      UINT32_FIELDS.each { |f| fields[f] = fields.fetch(f).unpack("V*").freeze }
      INT16_FIELDS.each { |f| fields[f] = fields.fetch(f).unpack("s<*").freeze }
      new(**fields)
    end

    def save(path)
      fields = FIELDS.to_h { |f| [f, public_send(f)] }
      UINT32_FIELDS.each { |f| fields[f] = fields[f].pack("V*") }
      INT16_FIELDS.each { |f| fields[f] = fields[f].pack("s<*") }
      File.open(path, "wb") { |f| Marshal.dump({ format: IMAGE_FORMAT, fields: fields }, f) }
    end

    IMAGE_FORMAT = "wakachi-marshal-2"
  end
end
