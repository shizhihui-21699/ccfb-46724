# frozen_string_literal: true

module WHS
  # WHS 统一舍入规则:保留 1 位小数时 0.05 进位(half up,向 +∞ 方向取整)。
  # 内部全部用 Rational 精确运算,杜绝二进制浮点误差,最后一刻才转 BigDecimal。
  module Rounding
    module_function

    def to_r(value)
      case value
      when Rational then value
      when BigDecimal then value.to_r
      when Integer then Rational(value)
      when Numeric then value.to_r
      when nil then raise ArgumentError, '不能把 nil 转为 Rational'
      else
        text = value.to_s.strip
        raise ArgumentError, "无法转为数值: #{value.inspect}" if text.empty?

        BigDecimal(text).to_r
      end
    end

    # 舍入到 1 位小数,0.05 一律向上进(例如 12.35 -> 12.4,-1.25 -> -1.2)
    def round1(value)
      scaled = scale_to_tenths(value)
      BigDecimal(scaled) / 10
    end

    # 舍入到最近整数,0.5 向上进(例如 1.5 -> 2,-1.5 -> -1)
    def round_int(value)
      (to_r(value) + Rational(1, 2)).floor
    end

    def scale_to_tenths(value)
      r = to_r(value) * 10
      whole = r.floor
      whole + (r - whole >= Rational(1, 2) ? 1 : 0)
    end
  end
end
