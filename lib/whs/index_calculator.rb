# frozen_string_literal: true

module WHS
  # 规则 5.9(指数取值表)与规则 5.8(软帽/硬帽)。
  # 入参一律是最近 20 场内的有效微分(18 洞口径,九洞已配对合成)。
  class IndexCalculator
    # 规则 5.9:有效微分数量 -> [取最低几场, 修正值(杆)]
    # 少于 3 场不出指数;19 场取最低 7 场,20 场取最低 8 场。
    TABLE = {
      3  => [1, -2],
      4  => [1, -1],
      5  => [1,  0],
      6  => [2, -1],
      7  => [2,  0],
      8  => [2,  0],
      9  => [3,  0],
      10 => [3,  0],
      11 => [3,  0],
      12 => [4,  0],
      13 => [4,  0],
      14 => [4,  0],
      15 => [5,  0],
      16 => [5,  0],
      17 => [6,  0],
      18 => [6,  0],
      19 => [7,  0],
      20 => [8,  0]
    }.freeze

    # differentials: BigDecimal 或 Rational 数组(最近 20 场)
    # 返回未加帽、已按 5.9 表舍入到 1 位的指数;不足 3 场返回 nil。
    def raw_index(differentials)
      n = differentials.size
      return nil if n < 3

      take, adjustment = TABLE.fetch(n)
      chosen = differentials.map { |d| Rounding.to_r(d) }.sort.first(take)
      average = chosen.sum / take
      Rounding.round1(average + adjustment)
    end

    # 规则 5.8:软帽 + 硬帽。
    # raw_index 与 low_index 均为 1 位小数的 BigDecimal(内部转 Rational 精确处理)。
    # low_index 为 nil(新会员,过去 12 个月无指数)时不触发任何帽。
    def apply_cap(raw_index, low_index)
      return raw_index if low_index.nil?

      raw = Rounding.to_r(raw_index)
      lhi = Rounding.to_r(low_index)
      excess = raw - lhi

      return raw_index if excess <= 3

      # 软帽:高出 LHI 3 杆以上的部分减半
      softened = lhi + 3 + (excess - 3) / 2
      # 硬帽:任何情况下不超过 LHI + 5
      capped = [softened, lhi + 5].min
      Rounding.round1(capped)
    end
  end
end
