# frozen_string_literal: true

module WHS
  # 规则 6.1/6.2:球场差点(整数,四舍五入,0.5 向上)。
  # 18 洞:CH = HI × 坡度/113 + (球场难度值 − 球场标准杆)
  #  9 洞:同一公式,代入该九洞的难度值与坡度(规则 6.2)。
  # 尚无指数的会员按 HI = 0 处理(不产生让杆)。
  module CourseHandicap
    module_function

    def calculate(handicap_index, tee)
      hi = handicap_index.nil? ? 0 : Rounding.to_r(handicap_index)
      cr = Rounding.to_r(tee.course_rating)
      par = Rational(tee.course_par)
      slope = Rational(tee.slope_rating)

      raw = hi * slope / 113 + (cr - par)
      Rounding.round_int(raw)
    end
  end
end
