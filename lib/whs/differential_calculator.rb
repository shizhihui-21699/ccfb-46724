# frozen_string_literal: true

module WHS
  # 规则 5.2:Score Differential(成绩微分)。
  #   微分 = 113 / 坡度 × (调整后总杆 − 球场难度值 − PCC)
  # PCC 为正表示当日场况偏难、杆数虚高,减去 PCC 抵消场况影响;为负反向修正。
  # 结果保留 1 位小数(0.05 进位)。九洞卡传入九洞 PCC。
  module DifferentialCalculator
    module_function

    # 返回精确 Rational(未舍入),供 PCC 统计使用,避免提前舍入放大误差。
    def raw_differential(adjusted_gross_score, tee, pcc = 0)
      ags = Rational(adjusted_gross_score)
      cr = Rounding.to_r(tee.course_rating)
      slope = Rational(tee.slope_rating)
      p = Rounding.to_r(pcc)

      Rational(113, slope) * (ags - cr - p)
    end

    # 对外口径:舍入到 1 位小数的 BigDecimal。
    def differential(adjusted_gross_score, tee, pcc = 0)
      Rounding.round1(raw_differential(adjusted_gross_score, tee, pcc))
    end
  end
end
