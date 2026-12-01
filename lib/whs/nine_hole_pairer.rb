# frozen_string_literal: true

module WHS
  # 规则 5.1b/5.2b:九洞成绩处理。
  #
  # 单张九洞卡先独立计算九洞微分(1 位小数)并挂起,不进入指数口径;
  # 同一会员的下一张九洞卡到场后,两张卡配对成一场:
  #   合成微分 = 九洞微分 A + 九洞微分 B(结果再保留 1 位小数)
  # 合成场日期取后一张卡(第二张)的比赛日期。
  # 两张卡可以来自不同球场/不同发球台,各自使用自己的评级与 PCC。
  module NineHolePairer
    module_function

    def combine(first_differential, second_differential)
      Rounding.round1(Rounding.to_r(first_differential) + Rounding.to_r(second_differential))
    end
  end
end
