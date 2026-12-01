# frozen_string_literal: true

module WHS
  # 规则 5.6:Playing Conditions Calculation(当日球场条件计算,PCC)。
  #
  # 同一球场、同一天至少 8 张有效 18 洞卡才触发;PCC 为 -1、0、+1、+2、+3 整数。
  # 对每张卡取"未舍入、且不含 PCC 的原始微分"与球员当前指数之差:
  #   差值 = 原始微分 − HI(无指数者不参与统计)
  # 取全部差值的中位数,按 WHS 阈值带映射到整数档位。
  # 卡数不足 8 张时 PCC = 0(普通比赛日的默认情形)。
  class PccCalculator
    # entries: [{ raw_differential: Rational, handicap_index: BigDecimal|nil }]
    def calculate(entries)
      eligible = entries.reject { |e| e[:handicap_index].nil? }
      return 0 if eligible.size < 8

      diffs = eligible.map do |e|
        Rounding.to_r(e[:raw_differential]) - Rounding.to_r(e[:handicap_index])
      end
      median = median_rational(diffs.sort)

      # 显式阈值带(中位数差 -> PCC 档位):
      #   <= -1.0        => -1
      #   -1.0 .. 0.5    =>  0(0.5 含)
      #    0.5 .. 1.5    => +1(1.5 含)
      #    1.5 .. 2.5    => +2
      #   >= 2.5         => +3
      return -1 if median <= -1
      return 3 if median >= 2.5
      return 2 if median > 1.5
      return 1 if median > 0.5

      0
    end

    private

    def median_rational(sorted)
      n = sorted.size
      mid = n / 2
      n.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
    end
  end
end
