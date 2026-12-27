# frozen_string_literal: true

module Kanaashi
  # char.def: character categories and the code point -> category table.
  #
  # Follows MeCab 0.996 CharProperty::compile (char_property.cpp) and CharInfo
  # (char_property.h). Each code point gets one packed Integer:
  #
  #   bits  0..17  type          bitmask of every category listed for the range
  #   bits 18..25  default_type  id of the first category listed
  #   bits 26..29  length        from the first category's definition
  #   bit  30      group
  #   bit  31      invoke
  #
  # The table covers 0x0000..0xFFFE, like MeCab's (0xffff entries). Code points
  # outside the BMP are looked up as 0, because MeCab's utf8_to_ucs2 returns 0
  # for 4-byte sequences.
  class CharTable
    TYPE_MASK = (1 << 18) - 1
    TABLE_SIZE = 0xffff

    attr_reader :categories, :table

    # categories: Array of [name, invoke, group, length], index = category id
    def initialize(categories, table)
      @categories = categories
      @table = table
    end

    def self.parse(text)
      categories = []
      by_name = {}
      ranges = []

      text.each_line do |line|
        line = line.chomp
        next if line.empty? || line.start_with?("#")

        cols = line.split(/[\t ]+/).reject(&:empty?)
        raise ArgumentError, "char.def format error: #{line}" if cols.size < 2

        if cols[0].start_with?("0x")
          low_s, high_s = cols[0].split("..", 2)
          low = Integer(low_s, 16)
          high = high_s ? Integer(high_s, 16) : low
          unless low >= 0 && low < 0xffff && high >= 0 && high < 0xffff && low <= high
            raise ArgumentError, "char.def range error: #{line}"
          end

          names = []
          cols[1..].each do |c|
            break if c.start_with?("#")
            raise ArgumentError, "char.def: category #{c} is undefined" unless by_name.key?(c)

            names << c
          end
          ranges << [low, high, names]
        else
          raise ArgumentError, "char.def format error: #{line}" if cols.size < 4

          name = cols[0]
          raise ArgumentError, "char.def: category #{name} defined twice" if by_name.key?(name)

          id = categories.size
          by_name[name] = id
          categories << [name, Integer(cols[1], 10), Integer(cols[2], 10), Integer(cols[3], 10)].freeze
        end
      end

      raise ArgumentError, "char.def: too many categories (>= 18)" if categories.size >= 18
      raise ArgumentError, "char.def: DEFAULT is undefined" unless by_name.key?("DEFAULT")
      raise ArgumentError, "char.def: SPACE is undefined" unless by_name.key?("SPACE")

      encode = lambda do |names|
        first = categories[by_name.fetch(names[0])]
        type = 0
        # MeCab adds (not ORs) 1 << id for every listed category.
        names.each { |n| type += (1 << by_name.fetch(n)) }
        type | (by_name.fetch(names[0]) << 18) | (first[3] << 26) | (first[2] << 30) | (first[1] << 31)
      end

      table = Array.new(TABLE_SIZE, encode.call(["DEFAULT"]))
      ranges.each do |low, high, names|
        info = encode.call(names)
        (low..high).each { |cp| table[cp] = info }
      end

      new(categories.freeze, table.freeze)
    end

    def category_id(name)
      @categories.index { |c| c[0] == name }
    end

    def info(cp)
      cp < TABLE_SIZE ? @table[cp] : @table[0]
    end

    def self.type(info) = info & TYPE_MASK
    def self.default_type(info) = (info >> 18) & 0xff
    def self.length(info) = (info >> 26) & 0xf
    def self.group?(info) = ((info >> 30) & 1) == 1
    def self.invoke?(info) = ((info >> 31) & 1) == 1
  end
end
